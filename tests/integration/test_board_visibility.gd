extends GutTest
## Hotfix 0.3.1 (D-69): on a zoomed board (cells kept >= 40 dp, D-48) some
## arrows start outside the view. Production bug: on a Samsung Galaxy S26
## Ultra (450 dpi at FHD+, 600 at QHD+) Barkhide Wyvern opens with arrow a02
## (column 0) fully off screen; the player cleared every arrow they could see,
## the board looked empty and the level "never completed". A player who never
## pans must still be able to finish every level: the board may never look
## empty while arrows remain, and a hint always shows its arrow.
##
## Board sizes are in dp (headless runs have no screen density, so Ui.dp is
## 1:1): the measured board of the puzzle screen divided by the device's
## px-per-dp. The layout depends only on that ratio.

## name -> board size in dp
const PROFILES := {
	# 1080x2340 at 450 dpi (Samsung S2x Ultra FHD+ default; QHD+ 600 dpi is
	# the same in dp): board 640x1084 px at 1.875 px/dp -> zoom 1.289.
	"s26_ultra": Vector2(341.3, 578.1),
	# CI phone emulator P3, 1080x2400 at 420 dpi: board 640x1112 px at 1.75 px/dp.
	"p3_420dpi": Vector2(365.7, 635.4),
	# Lenovo Tab P12 class tablet, 1600x2560 at 320 dpi: board 720x848 px at 0.9 px/dp.
	"tablet": Vector2(800.0, 942.2),
	# Narrowest supported phone column (360 dp wide window).
	"narrow": Vector2(320.0, 520.0),
}

var _campaign: Campaign


func before_all() -> void:
	_campaign = Campaign.load_file().campaign


func _board(level_id: String, size: Vector2, reduce_motion := false) -> BoardView:
	var v := BoardView.new()
	v.size = size
	v.reduce_motion = reduce_motion
	add_child_autofree(v)
	v.bind(PuzzleSession.new(LevelData.load_file(_campaign.level_path(level_id)).level))
	return v


## What the player can see of an arrow: any of its cells on screen.
func _visible(v: BoardView, id: String) -> bool:
	for c in v.session.board.arrow(id).cells:
		if v.is_cell_visible(c):
			return true
	return false


func _visible_count(v: BoardView) -> int:
	var n := 0
	for id in v.session.board.remaining_ids():
		if _visible(v, id):
			n += 1
	return n


func _run_frames(v: BoardView, dt: float, max_frames := 2000) -> void:
	var n := 0
	while v.is_processing() and n < max_frames:
		v._process(dt)
		n += 1


## A finger on a cell of the arrow that is on screen.
func _touch_visible(v: BoardView, id: String) -> bool:
	for c in v.session.board.arrow(id).cells:
		if v.is_cell_visible(c):
			AppDriver.new(self, "vis").tap_at(v, v.cell_center(c))
			return true
	return false


## Plays like a person who never pans or zooms and has no hints left: taps
## a free arrow they can see. Returns "" or what went wrong.
func _play_without_panning(v: BoardView, dt := 1.0 / 60.0) -> String:
	var s := v.session
	var taps: Array = []
	v.arrow_tapped.connect(func(id): taps.append(id))
	for _i in s.board.total_count() * 3:
		if s.is_complete():
			return ""
		if _visible_count(v) == 0:
			return "%d arrow(s) left but none on screen (%s)" % [s.board.remaining_count(), s.board.remaining_ids()]
		var pick := ""
		for id in s.board.remaining_ids():
			if s.board.is_removable(id) and _visible(v, id):
				pick = id
				break
		if pick == "":
			return "no free arrow on screen (%s left, free: %s)" % [s.board.remaining_ids(), s.board.removable_ids()]
		taps.clear()
		_touch_visible(v, pick)
		if taps != [pick]:
			return "a tap on %s's visible cell gave %s" % [pick, taps]
		if s.tap(pick).result != PuzzleSession.TapResult.REMOVED:
			return "%s was not removable" % pick
		v.play_exit(pick)
		_run_frames(v, dt)
		if v.is_animating():
			return "exit of %s never finished" % pick
	return "" if s.is_complete() else "not complete after many moves"


## The player panned to the far right: column 0 (a02) is off screen.
func _panned_right(v: BoardView) -> void:
	v.pan_by(Vector2(-5000, 0))
	assert_false(_visible(v, "a02"), "precondition: a02 off screen after panning right")


# --- the reported case --------------------------------------------------------

func test_barkhide_wyvern_on_s26_ultra_opens_with_a02_on_screen() -> void:
	# 0.3.0 opened this board (zoom 1.289) centred on its grid, which put
	# column 0 entirely off screen; the opening view now centres the arrows.
	var v := _board("barkhide_wyvern", PROFILES.s26_ultra)
	assert_almost_eq(v.zoom, 1.289, 0.01, "board opens zoomed as on the S26 Ultra")
	assert_true(_visible(v, "a02"), "a02 (column 0) on screen at the start")


func test_opening_view_follows_layout_passes() -> void:
	# The puzzle screen binds the board before layout and then resizes it,
	# possibly through a size where nothing fits; the opening view must end up
	# the same as with the final size from the start.
	var direct := _board("barkhide_wyvern", PROFILES.s26_ultra)
	var v := BoardView.new()
	add_child_autofree(v)
	v.bind(direct.session)
	for sz in [Vector2(341.3, 12.0), Vector2(60.0, 578.1), PROFILES.s26_ultra]:
		v.size = sz
	assert_eq(v.pan, direct.pan, "same opening view after intermediate sizes")
	assert_true(_visible(v, "a02"))


func test_barkhide_wyvern_on_s26_ultra_can_be_finished_without_panning_or_hints() -> void:
	var v := _board("barkhide_wyvern", PROFILES.s26_ultra)
	assert_eq(_play_without_panning(v), "")
	assert_true(v.session.is_complete(), "level complete")


func test_board_never_looks_empty_while_an_arrow_remains() -> void:
	var v := _board("barkhide_wyvern", PROFILES.s26_ultra)
	_panned_right(v)
	var s := v.session
	# The certified solution without a02 clears every other arrow.
	for id in ["a06", "a05", "a08", "a09", "a04", "a03", "a01", "a07"]:
		assert_eq(s.tap(id).result, PuzzleSession.TapResult.REMOVED, id)
		v.play_exit(id)
		_run_frames(v, 1.0 / 120.0)
	assert_eq(s.board.remaining_ids(), ["a02"])
	assert_true(_visible(v, "a02"), "the last arrow is brought on screen once the others have left")


func test_a_free_arrow_is_on_screen_after_every_exit() -> void:
	# The player keeps the view on the right half; every free arrow ends up
	# on the left. No hint, no pan: the board must still offer a move.
	var v := _board("barkhide_wyvern", PROFILES.s26_ultra)
	var s := v.session
	for _i in s.board.total_count():
		var id := ""   # the rightmost free arrow: what is left drifts left
		for r in s.board.removable_ids():
			if id == "" or v._arrow_mid(r).x > v._arrow_mid(id).x:
				id = r
		v.pan_by(Vector2(-5000, 0))
		assert_eq(s.tap(id).result, PuzzleSession.TapResult.REMOVED, id)
		v.play_exit(id)
		_run_frames(v, 1.0 / 60.0)
		if s.is_complete():
			break
		var free_on_screen: Array = s.board.removable_ids().filter(func(r): return _visible(v, r))
		assert_false(free_on_screen.is_empty(), "after %s: a free arrow on screen (free: %s)" % [id, s.board.removable_ids()])
	assert_true(s.is_complete())


func test_hint_brings_its_arrow_on_screen() -> void:
	var v := _board("barkhide_wyvern", PROFILES.s26_ultra)
	_panned_right(v)
	v.show_hint("a02")
	assert_true(_visible(v, "a02"), "hinted arrow on screen")
	assert_eq(v.hint_id(), "a02")


func test_finishing_animations_early_also_keeps_an_arrow_on_screen() -> void:
	# App sent to the background / pause menu mid-exit (finish_animations).
	var v := _board("barkhide_wyvern", PROFILES.s26_ultra)
	_panned_right(v)
	var s := v.session
	for id in ["a06", "a05", "a08", "a09", "a04", "a03", "a01", "a07"]:
		s.tap(id)
		v.play_exit(id)
		v.finish_animations()
	assert_true(_visible(v, "a02"))


# Every level x many phone / tablet profiles: tests/content/test_board_fit.gd.


# --- frame timing (120 Hz / variable refresh / stalls) ------------------------

func test_exit_completes_once_for_any_frame_delta() -> void:
	for dt in [0.0, 1.0 / 240.0, 1.0 / 120.0, 1.0 / 60.0, 0.25, 5.0]:
		for rm in [false, true]:
			var v := _board("barkhide_wyvern", PROFILES.s26_ultra, rm)
			var done: Array = []
			v.exit_finished.connect(func(id): done.append(id))
			v.session.tap("a06")
			v.play_exit("a06")
			if dt == 0.0:
				for _i in 10:
					v._process(0.0)   # zero-length frames never finish nor stall it
				assert_true(v.is_animating(), "dt=0 keeps animating")
				_run_frames(v, 1.0 / 120.0)
			else:
				_run_frames(v, dt)
			assert_false(v.is_animating(), "dt=%s rm=%s: exit finished" % [dt, rm])
			assert_eq(done, ["a06"], "dt=%s rm=%s: exit_finished exactly once" % [dt, rm])
			remove_child(v)
			v.free()


# --- the real puzzle screen, with and without ads -----------------------------

## Barkhide Wyvern through the real screen as the S26 Ultra lays it out
## (720x1560 logical, 1.875 logical px per dp = density 300 on the logical
## viewport), after dragons 1-5 so an interstitial
## is due (D-63). The player never pans and uses no hint: taps free arrows
## on screen. Must reach Results for both the with-ads build (mock SDK, consent
## done, interstitial loaded) and the no-ads build (base provider).
func _complete_on_phone_screen(provider: AdProvider) -> String:
	var app := AppDriver.new(self, "visibility")
	app.start()
	app.host.size = Vector2(720, 1560)
	Ui.dpi_override = 300.0
	Game.set_setting("reduce_motion", false)
	Game.set_ad_provider(provider)
	if provider is MockAdProvider:
		provider.consent_info_updated.emit(provider.consent_info())
		provider.initialized.emit()
	Game.progression.data.tutorial_done = true
	for l in ["forest_drake", "fern_wyrmling", "mossback_drake", "thornclaw_whelp", "dewwing_drake"]:
		Game.progression.complete_level(l)
		Game.progression.mark_awakening_seen(Game.campaign.creature_of_level(l))
		Game.ads.on_level_completed(false)
	Game.persist()
	var due := Game.ads.dragons_since_interstitial()
	Game.reset_to("level_select")
	await wait_process_frames(2)   # one screen per frame, as a player opens them
	Game.go("puzzle", {"level_id": "barkhide_wyvern"})
	await wait_process_frames(3)
	var pz := app.screen()
	var v: BoardView = pz.board
	var why := ""
	if due < 4:
		why = "interstitial not due (%d)" % due
	elif v.zoom < 1.2:
		why = "precondition: the board should open zoomed as on the S26 Ultra (board %s, zoom %.3f)" % [v.size, v.zoom]
	var pid := pz.get_instance_id()
	for _i in 30:
		if why != "" or Game.current_screen_name() != "puzzle":
			break
		await app.board_idle(v)
		if not is_instance_valid(v) or v.session.is_complete():
			break   # navigating to Results
		var pick := ""
		for id in v.session.board.remaining_ids():
			if v.session.board.is_removable(id) and _visible(v, id):
				pick = id
				break
		if pick == "":
			why = "no free arrow on screen; %s left; looks empty=%s" % [v.session.board.remaining_ids(), _visible_count(v) == 0]
			break
		_touch_visible(v, pick)
		if v.session.is_complete():
			break   # the last arrow is leaving; Results follow
	if why == "":
		await app.screen_changed_from(pid)
		if Game.current_screen_name() != "level_complete":
			why = "stuck on %s; %s left, looks empty=%s" % [Game.current_screen_name(),
				v.session.board.remaining_ids() if is_instance_valid(v) else [], is_instance_valid(v) and _visible_count(v) == 0]
		else:
			var stars := app.screen().find_child("Stars", true, false) as StarRow
			await wait_until(func(): return stars.revealed, 3.0)   # let Results settle before teardown
	Ui.dpi_override = 0.0
	app.stop()
	await wait_process_frames(3)
	return why


func test_phone_screen_completes_with_ads_and_interstitial_due() -> void:
	var mock := MockAdProvider.new()
	mock.manual = true   # callbacks only when the test emits them
	assert_eq(await _complete_on_phone_screen(mock), "")
	assert_eq(mock.count("show_interstitial"), 0, "no ad during the puzzle")


func test_phone_screen_completes_in_the_no_ads_build() -> void:
	assert_eq(await _complete_on_phone_screen(AdProvider.new()), "")
