extends GutTest
## Interstitial slots through the real screens with a manual mock SDK
## (0.3.0, D-63; docs/ADS_V0_3.md §6 T9-T13): no ad during the puzzle or the
## awakening, none on Back, one on Continue after the 4th first-time dragon.

var app: AppDriver
var mock: MockAdProvider
var t := [1000.0]


func before_each() -> void:
	app = AppDriver.new(self, "interstitial")
	app.start()
	Game.set_setting("reduce_motion", true)
	mock = MockAdProvider.new()
	mock.manual = true
	Game.set_ad_provider(mock)
	t[0] = 1000.0
	Game.ads.clock = func() -> float: return t[0]
	Game.ads.interstitials.launched_at = 0.0
	mock.consent_info_updated.emit(mock.consent_info())
	mock.initialized.emit()
	await wait_process_frames(1)


func after_each() -> void:
	app.stop()
	await wait_process_frames(3)


func _clear_first_three() -> void:
	for l in ["forest_drake", "fern_wyrmling", "mossback_drake"]:
		Game.progression.complete_level(l)
		Game.progression.mark_awakening_seen(Game.campaign.creature_of_level(l))
		Game.ads.on_level_completed(false)


## Solves thornclaw_whelp (the 4th dragon) by taps and returns on the
## freshly awakened dragon's page.
func _fourth_dragon_to_its_page() -> Control:
	Game.reset_to("level_select")
	Game.go("puzzle", {"level_id": "thornclaw_whelp"})
	await wait_process_frames(3)
	await app.solve_current_puzzle()
	assert_eq(Game.current_screen_name(), "level_complete", "results after the solve")
	assert_eq(mock.count("show_interstitial"), 0, "nothing during or right after the puzzle")
	var results := app.screen().get_instance_id()
	assert_true(app.press("NextButton"))
	await app.screen_changed_from(results)
	var aw := app.screen()
	assert_eq(Game.current_screen_name(), "awakening")
	assert_eq(mock.count("show_interstitial"), 0, "Results -> Next with an awakening pending is not a slot")
	aw.handle_back()   # skip the reveal
	await wait_until(func(): return aw.finished, 5.0)
	assert_eq(mock.count("show_interstitial"), 0, "never during the awakening")
	var aw_id := aw.get_instance_id()
	aw.handle_back()   # Continue at the end
	await app.screen_changed_from(aw_id)
	assert_eq(Game.current_screen_name(), "creature_detail")
	return app.screen()


func test_continue_on_the_fourth_dragon_page_shows_one_ad() -> void:
	_clear_first_three()
	assert_eq(mock.count("load_interstitial"), 1, "preloaded one dragon early")
	mock.interstitial_loaded.emit()
	var page: Control = await _fourth_dragon_to_its_page()
	assert_eq(Game.progression.ad_dragons_since_interstitial(), 4)
	assert_true(app.press("ContinueButton"))
	assert_eq(mock.count("show_interstitial"), 1, "one interstitial at the natural transition")
	assert_eq(Game.progression.ad_dragons_since_interstitial(), 0)
	assert_true(Game.ad_fullscreen, "timers hold under the ad")
	mock.interstitial_closed.emit()
	assert_false(Game.ad_fullscreen)
	await app.screen_changed_from(page.get_instance_id())
	assert_eq(Game.current_screen_name(), "puzzle", "Continue leads on to the next puzzle")


func test_back_on_the_dragon_page_never_shows_an_ad() -> void:
	_clear_first_three()
	mock.interstitial_loaded.emit()
	await _fourth_dragon_to_its_page()
	Game.back()
	await wait_process_frames(2)
	assert_eq(mock.count("show_interstitial"), 0, "Back is never an ad slot")
	assert_eq(Game.progression.ad_dragons_since_interstitial(), 4, "still due for the next slot")


func test_not_loaded_means_no_ad_and_no_wait() -> void:
	_clear_first_three()
	var page: Control = await _fourth_dragon_to_its_page()
	assert_true(app.press("ContinueButton"))
	assert_eq(mock.count("show_interstitial"), 0, "only if already loaded")
	await app.screen_changed_from(page.get_instance_id())
	assert_eq(Game.current_screen_name(), "puzzle", "the game goes on at once")
	assert_eq(Game.progression.ad_dragons_since_interstitial(), 4, "still due")


func test_tutorial_never_counts_or_shows() -> void:
	Game.ads.on_level_completed(true)
	assert_eq(Game.progression.ad_dragons_since_interstitial(), 0)
	assert_eq(Game.ads.interstitial_blocked_reason("tutorial"), "context", "the tutorial is never a slot")
	Game.progression.set_ad_dragons_since_interstitial(9)
	mock.interstitial_loaded.emit()
	assert_eq(Game.ads.interstitial_blocked_reason("tutorial"), "context")
	assert_false(Game.ads.maybe_show_interstitial("tutorial"))
	assert_eq(mock.count("show_interstitial"), 0)
