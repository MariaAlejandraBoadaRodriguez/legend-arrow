extends GutTest
## Hotfix 0.3.1 (D-69, owner 2026-12-06): every level x phone/tablet profile.
## At level start every arrow must be fully on screen, or reachable without
## panning: a player who never pans or zooms and never uses a hint (free hints
## run out; the no-ads build has no more) must always have a free arrow on
## screen until the level is complete, for several play orders.
##
## Board sizes come from the real puzzle screen laid out at each profile's
## logical viewport (canvas_items stretch, expand) and density. The report of
## which levels start with arrows off screen is printed and written to
## build/reports/board_fit.md.

## name -> [physical px, dpi]
const PROFILES := {
	"s26_ultra_fhd": [Vector2i(1080, 2340), 450.0],   # Galaxy S2x Ultra default (QHD+ 1440x3120 @ 600 is identical in dp)
	"small_720p": [Vector2i(720, 1280), 320.0],        # small 16:9 phone (P1)
	"narrow_360dp": [Vector2i(1080, 2340), 480.0],     # 360 dp wide, the narrowest common width
	"tall_20_9": [Vector2i(1080, 2400), 420.0],        # P3, CI phone emulator
	"tall_21_9": [Vector2i(1080, 2520), 440.0],        # 21:9 phone
	"fold_cover": [Vector2i(1080, 2520), 420.0],       # foldable cover screen class (about 21:9, 411 dp)
	"fold_inner": [Vector2i(1856, 2160), 420.0],       # foldable inner screen, near-square
	"tablet_7in": [Vector2i(1200, 1920), 320.0],       # P5
	"tablet_11in": [Vector2i(1600, 2560), 320.0],      # P6, Lenovo Tab P12 class
}
const SEEDS := [1, 2, 3]

var _campaign: Campaign
var _boards := {}   # profile -> [board size, dpi_override]


func before_all() -> void:
	_campaign = Campaign.load_file().campaign


func after_each() -> void:
	Ui.dpi_override = 0.0


## The canvas_items/expand logical viewport of a 720x1280 project.
static func logical_size(phys: Vector2i) -> Vector2:
	var ar := float(phys.x) / float(phys.y)
	return Vector2(maxf(720.0, 1280.0 * ar), maxf(1280.0, 720.0 / ar))


## dpi_override that gives this profile's logical px per dp (headless: Ui.dp
## applies the override to the logical viewport).
static func logical_dpi(phys: Vector2i, dpi: float) -> float:
	return dpi * logical_size(phys).x / float(phys.x)


## The board's size on the real puzzle screen at a profile.
func _measure(profile: String) -> Array:
	if _boards.has(profile):
		return _boards[profile]
	var spec: Array = PROFILES[profile]
	var app := AppDriver.new(self, "fit")
	app.start()
	app.host.size = logical_size(spec[0])
	Ui.dpi_override = logical_dpi(spec[0], spec[1])
	Game.progression.data.tutorial_done = true
	Game.go("puzzle", {"level_id": "barkhide_wyvern"})
	await wait_process_frames(3)
	var size: Vector2 = app.screen().board.size
	app.stop()
	await wait_process_frames(2)
	_boards[profile] = [size, Ui.dpi_override]
	return _boards[profile]


func _board(level_id: String, size: Vector2) -> BoardView:
	var v := BoardView.new()
	v.size = size
	add_child(v)
	v.bind(PuzzleSession.new(LevelData.load_file(_campaign.level_path(level_id)).level))
	return v


## Everything drawn for the arrow (line, joints, head) inside the view.
static func fully_visible(v: BoardView, id: String) -> bool:
	var view := Rect2(Vector2.ZERO, v.size).grow(0.5)
	var a := v.session.board.arrow(id)
	var c := v.cell_size()
	var hw := c * BoardView.LINE_WIDTH * 0.5
	for cell in a.cells:
		var p := v.cell_center(cell)
		if not view.encloses(Rect2(p - Vector2(hw, hw), Vector2(hw, hw) * 2.0)):
			return false
	var dir := Vector2(a.direction())
	var head := v.cell_center(a.head())
	var tip := head + dir * c * BoardView.HEAD_LEN
	var base := head + dir * c * (BoardView.HEAD_LEN - 0.38)
	var n := Vector2(-dir.y, dir.x) * c * BoardView.HEAD_HALF_W
	for p in [tip, base + n, base - n]:
		if not view.has_point(p):
			return false
	return true


static func on_screen(v: BoardView, id: String) -> bool:
	for cell in v.session.board.arrow(id).cells:
		if v.is_cell_visible(cell):
			return true
	return false


## No panning, no hints: taps a random free arrow that is on screen.
func _play_blind(v: BoardView, seed: int) -> String:
	var s := v.session
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var taps: Array = []
	var cb := func(id): taps.append(id)
	v.arrow_tapped.connect(cb)
	while not s.is_complete():
		var free: Array = s.board.removable_ids().filter(func(id): return on_screen(v, id))
		if free.is_empty():
			return "no free arrow on screen with %d left (free off screen: %s)" % [s.board.remaining_count(), s.board.removable_ids()]
		var pick: String = free[rng.randi() % free.size()]
		taps.clear()
		for cell in s.board.arrow(pick).cells:
			if v.is_cell_visible(cell):
				AppDriver.new(self, "fit").tap_at(v, v.cell_center(cell))
				break
		if taps != [pick]:
			return "tap on %s gave %s" % [pick, taps]
		s.tap(pick)
		v.play_exit(pick)
		var n := 0
		while v.is_processing() and n < 500:
			v._process(1.0 / 60.0)
			n += 1
	v.arrow_tapped.disconnect(cb)
	return ""


func test_every_level_on_every_profile_is_fully_visible_or_reachable() -> void:
	var failures: Array = []
	var report: Array[String] = ["# Board fit at level start (generated by tests/content/test_board_fit.gd)", "",
		"| Profile | Board (logical px) | px per dp | Levels fully on screen at start | Levels with arrows off screen at start (count) |",
		"|---|---|---|---|---|"]
	for profile in PROFILES:
		var m: Array = await _measure(profile)
		Ui.dpi_override = m[1]
		var all_visible := 0
		var partial: Array[String] = []
		for w in _campaign.worlds:
			for l in _campaign.levels_in_world(w.id):
				var v := _board(l, m[0])
				var hidden := v.session.board.all_ids().filter(func(id): return not fully_visible(v, id))
				if hidden.is_empty():
					all_visible += 1
				else:
					partial.append("%s(%d)" % [l, hidden.size()])
					for seed in SEEDS:
						v.session.restart()
						v.bind(v.session)   # back to the opening view
						var why := _play_blind(v, seed)
						if why != "":
							failures.append("%s %s seed %d: %s" % [profile, l, seed, why])
							break
				v.free()
		Ui.dpi_override = 0.0
		report.append("| %s | %dx%d | %.3f | %d / 100 | %d: %s |" % [profile, int(m[0].x), int(m[0].y), m[1] / 160.0,
			all_visible, partial.size(), ", ".join(partial)])
	report.append("")
	report.append("Every level on every profile above was also finished by a player who never pans, zooms or uses a hint, in %d random orders (D-69). An arrow counts as fully on screen when its line, joints and head are inside the board view." % SEEDS.size())
	print("\n".join(report))
	DirAccess.make_dir_recursive_absolute("res://build/reports")
	var f := FileAccess.open("res://build/reports/board_fit.md", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(report) + "\n")
		f.close()
	assert_eq(failures, [], "%d level x profile x seed failure(s)" % failures.size())
