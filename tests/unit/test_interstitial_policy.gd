extends GutTest
## Interstitial cadence and gates (0.3.0, D-63; docs/ADS_V0_3.md §6 T9-T16)
## and remote-config clamping (spec §17).

const AFTER := InterstitialPolicy.CONTEXT_AFTER_DRAGON
const NEXT := InterstitialPolicy.CONTEXT_RESULTS_NEXT
const LATE := 10000.0   # well past the launch gate and any cooldown


func _adult() -> InterstitialPolicy:
	return InterstitialPolicy.new(RemoteConfig.new(), false)


func test_never_for_child_or_unknown_audience() -> void:
	var p := InterstitialPolicy.new(RemoteConfig.new(), true)
	assert_eq(p.blocked_reason(LATE, AFTER, 50), "restricted_audience")


func test_cadence_every_four_first_time_dragons() -> void:
	var p := _adult()
	for n in [0, 1, 2, 3]:
		assert_eq(p.blocked_reason(LATE, AFTER, n), "not_due", "%d dragons: no ad" % n)
	assert_true(p.allowed(LATE, AFTER, 4), "the 4th dragon makes it due")
	assert_true(p.allowed(LATE, NEXT, 7), "still due if a slot was missed")
	assert_true(p.almost_due(3), "preload one dragon early")
	assert_false(p.almost_due(2))


func test_only_the_two_slots() -> void:
	var p := _adult()
	for ctx in ["launch", "resume", "back", "tutorial", "puzzle", "awakening", "failure", "between_levels", ""]:
		assert_eq(p.blocked_reason(LATE, ctx, 4), "context", ctx)
	assert_true(p.allowed(LATE, AFTER, 4))
	assert_true(p.allowed(LATE, NEXT, 4))


func test_not_in_the_first_120_seconds_after_launch() -> void:
	var p := _adult()
	p.launched_at = 1000.0
	assert_eq(p.blocked_reason(1119.9, AFTER, 4), "launch")
	assert_true(p.allowed(1120.0, AFTER, 4))


func test_180_seconds_after_any_fullscreen_ad() -> void:
	var p := _adult()
	p.on_fullscreen_ad(5000.0)   # e.g. a rewarded ad closing
	assert_eq(p.blocked_reason(5179.9, AFTER, 4), "cooldown")
	assert_true(p.allowed(5180.0, AFTER, 4))
	p.on_fullscreen_ad(4000.0)   # an older timestamp never moves the gate back
	assert_eq(p.blocked_reason(5100.0, AFTER, 4), "cooldown")


func test_no_per_session_cap() -> void:
	var p := _adult()
	var now := 1000.0
	for i in 10:
		assert_true(p.allowed(now, AFTER, 4), "ad %d allowed" % (i + 1))
		p.on_fullscreen_ad(now)
		now += 180.0


func test_remote_config_can_only_reduce_pressure() -> void:
	var rc := RemoteConfig.new()
	rc.apply({"dragons_between_interstitials": 1, "min_seconds_between_fullscreen": 10,
		"rewarded_enabled": true, "interstitials_enabled": true, "run_code": "x"})
	assert_eq(rc.dragons_between_interstitials, 4, "cannot go below 4")
	assert_eq(rc.min_seconds_between_fullscreen, 180)
	assert_true(rc.rewarded_enabled)
	rc.apply({"dragons_between_interstitials": 8, "min_seconds_between_fullscreen": 600, "interstitials_enabled": false, "rewarded_enabled": false})
	assert_eq(rc.dragons_between_interstitials, 8)
	assert_eq(rc.min_seconds_between_fullscreen, 600)
	assert_false(rc.interstitials_enabled)
	assert_false(rc.rewarded_enabled)
	rc.apply({"interstitials_enabled": true, "rewarded_enabled": true})
	assert_false(rc.interstitials_enabled, "cannot be switched back on remotely")
	assert_false(rc.rewarded_enabled)


func test_disabled_interstitials() -> void:
	var rc := RemoteConfig.new()
	rc.apply({"interstitials_enabled": false})
	var p := InterstitialPolicy.new(rc, false)
	assert_eq(p.blocked_reason(LATE, AFTER, 20), "disabled")


# --- AdService + Progression together (mock provider) ------------------------

var mock: MockAdProvider
var prog: Progression
var ads: AdService
var t := [0.0]


func before_each() -> void:
	mock = MockAdProvider.new()
	mock.manual = true
	var c := Campaign.from_dict({"schema_version": 2, "worlds": [{"id": "w"}], "dragons": [
		{"id": "d1", "world": "w", "levels": ["d1"]}, {"id": "d2", "world": "w", "levels": ["d2"]},
		{"id": "d3", "world": "w", "levels": ["d3"]}, {"id": "d4", "world": "w", "levels": ["d4"]},
		{"id": "d5", "world": "w", "levels": ["d5"]}, {"id": "d6", "world": "w", "levels": ["d6"]},
		{"id": "d7", "world": "w", "levels": ["d7"]}, {"id": "d8", "world": "w", "levels": ["d8"]}]})
	assert_true(c.errors.is_empty(), "test campaign: %s" % str(c.errors))
	prog = Progression.new(c.campaign, SaveSchema.defaults())
	ads = AdService.new(mock, AdConfig.test_config(), prog, null)
	ads.debug_build = true
	t[0] = 0.0
	ads.clock = func() -> float: return t[0]
	ads.start()
	mock.consent_info_updated.emit(mock.consent_info())
	mock.initialized.emit()


func _clear(level_id: String) -> void:
	prog.complete_level(level_id)
	ads.on_level_completed(false)


func test_counter_counts_first_time_dragons_only() -> void:
	_clear("d1")
	_clear("d1")   # replay
	_clear("d1")
	assert_eq(prog.ad_dragons_since_interstitial(), 1, "replays do not count")
	_clear("d2")
	_clear("d3")
	assert_eq(prog.ad_dragons_since_interstitial(), 3)


func test_no_ad_before_the_fourth_dragon_then_one_after_it() -> void:
	t[0] = 1000.0
	for l in ["d1", "d2", "d3"]:
		_clear(l)
		assert_false(ads.maybe_show_interstitial(AFTER), "no ad after %s" % l)
	assert_eq(mock.count("show_interstitial"), 0)
	assert_eq(mock.count("load_interstitial"), 1, "preloaded once at 3 (one dragon early)")
	mock.interstitial_loaded.emit()
	_clear("d4")
	assert_true(ads.maybe_show_interstitial(AFTER), "4th first-time dragon")
	assert_eq(prog.ad_dragons_since_interstitial(), 0, "counter reset")
	assert_false(ads.maybe_show_interstitial(NEXT), "one per load, not due any more")
	mock.interstitial_closed.emit()


func test_due_ad_waits_for_launch_gate_and_load_and_stays_due() -> void:
	assert_eq(ads.reward_state, AdService.RewardState.LOADING, "a rewarded preload is pending")
	for l in ["d1", "d2", "d3", "d4"]:
		_clear(l)
	t[0] = 60.0
	assert_eq(ads.interstitial_blocked_reason(AFTER), "launch")
	assert_false(ads.maybe_show_interstitial(AFTER))
	t[0] = 130.0
	assert_eq(ads.interstitial_blocked_reason(AFTER), "not_loaded", "only if already loaded")
	assert_false(ads.maybe_show_interstitial(AFTER), "never waits for a load")
	assert_eq(prog.ad_dragons_since_interstitial(), 4, "still due")
	mock.interstitial_loaded.emit()
	assert_true(ads.maybe_show_interstitial(NEXT), "shown at the next slot")


func test_180_seconds_after_a_rewarded_ad() -> void:
	t[0] = 1000.0
	mock.rewarded_loaded.emit()   # the background preload started by `initialized`
	assert_eq(ads.watch_for_hint(), "started")
	var pid: String = ads._current_pid
	assert_ne(pid, "", "rewarded ad showing")
	mock.rewarded_earned.emit(pid)
	t[0] = 1030.0
	mock.rewarded_closed.emit(pid)
	for l in ["d1", "d2", "d3", "d4"]:
		_clear(l)
	mock.interstitial_loaded.emit()
	t[0] = 1209.9
	assert_eq(ads.interstitial_blocked_reason(AFTER), "cooldown", "< 180 s after the rewarded ad closed")
	t[0] = 1210.0
	assert_true(ads.maybe_show_interstitial(AFTER))


func test_180_seconds_between_interstitials_and_no_session_cap() -> void:
	t[0] = 1000.0
	var shown := 0
	var levels := ["d1", "d2", "d3", "d4", "d5", "d6", "d7", "d8"]
	for i in levels.size():
		_clear(levels[i])
		if ads.interstitial_ready() == false and prog.ad_dragons_since_interstitial() >= 3:
			mock.interstitial_loaded.emit()
		if ads.maybe_show_interstitial(AFTER):
			shown += 1
			mock.interstitial_closed.emit()
	assert_eq(shown, 1, "8th dragon is due but within 180 s of the first ad")
	assert_eq(prog.ad_dragons_since_interstitial(), 4)
	t[0] += 180.0
	assert_true(ads.maybe_show_interstitial(NEXT), "second ad in the same session once 180 s passed")


func test_counter_persists_in_the_save() -> void:
	for l in ["d1", "d2", "d3"]:
		_clear(l)
	var json := JSON.stringify(prog.data)
	var back: Dictionary = SaveSchema.ints_from_json(JSON.parse_string(json))
	assert_eq(SaveSchema.sanitize(back), [] as Array[String])
	assert_eq(int(back.ads.dragons_since_interstitial), 3)
	var old := SaveSchema.defaults()
	old.erase("ads")   # a 0.2.x save
	assert_eq(SaveSchema.sanitize(old), [] as Array[String])
	assert_eq(int(old.ads.dragons_since_interstitial), 0, "0.2.x saves start at 0")
	var bad := SaveSchema.defaults()
	bad.ads = {"dragons_since_interstitial": "x"}
	SaveSchema.sanitize(bad)
	assert_eq(int(bad.ads.dragons_since_interstitial), 0)


func test_show_failure_keeps_the_ad_due() -> void:
	t[0] = 1000.0
	for l in ["d1", "d2", "d3", "d4"]:
		_clear(l)
	mock.interstitial_loaded.emit()
	assert_true(ads.maybe_show_interstitial(AFTER))
	mock.interstitial_show_failed.emit("boom")
	assert_eq(prog.ad_dragons_since_interstitial(), 4, "not shown -> still due")


func test_timer_holds_during_an_interstitial() -> void:
	var events := []
	ads.fullscreen_started.connect(func(): events.append("start"))
	ads.fullscreen_ended.connect(func(): events.append("end"))
	t[0] = 1000.0
	for l in ["d1", "d2", "d3", "d4"]:
		_clear(l)
	mock.interstitial_loaded.emit()
	ads.maybe_show_interstitial(AFTER)
	assert_eq(events, ["start"], "fullscreen_started -> Game.ad_fullscreen holds timers")
	mock.interstitial_closed.emit()
	assert_eq(events, ["start", "end"])


func test_never_banner_or_app_open() -> void:
	for l in ["d1", "d2", "d3", "d4", "d5"]:
		_clear(l)
	for c in mock.calls:
		assert_false(c.contains("banner") or c.contains("app_open"), c)
	assert_false(mock.has_method("load_banner"))
	assert_false(mock.has_method("load_app_open"))
