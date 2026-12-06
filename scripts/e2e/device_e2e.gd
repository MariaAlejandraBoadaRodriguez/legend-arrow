class_name DeviceE2E
extends Node
## On-device end-to-end journeys (brief §4 E2E 1-6), run inside the real APK
## on an emulator by scripts/android_e2e.sh. Debug builds only: release builds
## never read the trigger file.
##
## Interaction is real: every tap is an InputEventScreenTouch pushed through
## Input.parse_input_event at the control's on-screen position, so it travels
## the same path as a finger (window -> viewport -> GUI, with touch-to-mouse
## emulation for buttons). Ads use the scripted MockAdProvider: no live ad is
## ever requested. Results go to logcat ("LEGEND_E2E ...") and to
## user://e2e/result_<journey>.txt; screenshots to user://e2e/*.png.
##
## A journey ending in "_a" leaves state for its "_b" half, which runs after the
## CI script force-stops and relaunches the app.

const TRIGGER := "user://e2e_journey.txt"
const OUT_DIR := "user://e2e"
const JOURNEYS := ["fresh_install", "partial_a", "partial_b", "blocked_undo", "hint_ad",
	"awakening_replay", "settings_a", "settings_b", "replay_times", "background_resume", "rotate",
	"world_unlock", "memory_transitions", "promo",
	# 0.3.0 ads (docs/ADS_V0_3.md §6). cadence_*: mock provider, own clean data.
	"cadence_a", "cadence_b",
	# Real Google SDK with Google's TEST IDs (debug build only), consent
	# region forced with UMP debug settings, clean consent state each launch.
	"ads_real_consent_eea", "ads_real_consent_eea_decline", "ads_real_consent_other",
	"ads_real_consent_us", "ads_real_rewarded", "ads_real_interstitial",
	# Hotfix 0.3.1 (D-69): every World 1 dragon played by someone who never
	# pans; with Google's SDK (TEST IDs) and with the no-ads provider.
	"ads_real_w1_player", "w1_player_noads"]
const ACTION_DONE := "user://e2e_action_done"

var journey := ""
var mock: MockAdProvider
var _failed := ""
var _log: Array[String] = []
var _shots := 0
var _tap_stats := {"n": 0, "max_held": 0.0}  # board taps: count, longest press->release the board saw
var _frame_ms := {"puzzle": [], "awakening": []}  # per-frame times by screen (spec §14 budgets)


## UMP debug geography for a real-SDK journey, "" for mock journeys.
static func real_ads_geography(j: String) -> String:
	if not j.begins_with("ads_real_"):
		return ""
	if j.contains("_eea"):
		return "EEA"
	if j.ends_with("_us"):
		return "US_STATE"
	return "OTHER"


## The journey to run, or "" (release builds, or no trigger file).
static func requested_journey() -> String:
	if not OS.is_debug_build():
		return ""
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a.begins_with("--e2e="):
			return a.substr(6)
	if FileAccess.file_exists(TRIGGER):
		var j := FileAccess.get_file_as_string(TRIGGER).strip_edges()
		DirAccess.remove_absolute(TRIGGER)  # one run per trigger
		return j
	return ""


var _bg := {}   # background_resume: clock at pause / resume


func _notification(what: int) -> void:
	if journey != "background_resume" or Game.current_screen_name() != "puzzle":
		return
	var t: int = Game.current_screen().session.elapsed_ms()
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and not _bg.has("paused"):
		_bg.paused = t
		_bg.paused_at = Time.get_ticks_msec()
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN] and _bg.has("paused") and not _bg.has("resumed"):
		_bg.resumed = t
		_bg.resumed_at = Time.get_ticks_msec()


func _init(p_journey: String) -> void:
	journey = p_journey
	name = "DeviceE2E"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_run.call_deferred()


func _run() -> void:
	_say("START %s user_dir=%s %s" % [journey, OS.get_user_data_dir(), get_viewport().get_visible_rect().size])
	if not JOURNEYS.has(journey):
		_fail("unknown journey")
	else:
		await frames(10)
		await Callable(self, journey).call()
	for screen_name in _frame_ms:
		var stats := frame_stats(screen_name)
		if stats.n > 0:
			_log.append("frametime %s p50=%.1f ms p95=%.1f ms n=%d" % [screen_name, stats.p50, stats.p95, stats.n])
			_say("FRAMETIME %s p50=%.1f p95=%.1f n=%d" % [screen_name, stats.p50, stats.p95, stats.n])
	_say("TAPSTATS %s board_taps=%d max_press_to_release=%.3f s (BoardView.LONG_PRESS=%.1f s)" % [journey, _tap_stats.n, _tap_stats.max_held, BoardView.LONG_PRESS])
	if journey.begins_with("ads_real_") or journey.begins_with("cadence_") or journey == "hint_ad":
		_diag()   # ad + consent state, logged on every run (pass or fail)
		_say("ADSTATE %s %s" % [journey, Game.ads.debug_summary()])
	var verdict := "PASS" if _failed == "" else "FAIL"
	var f := FileAccess.open(OUT_DIR.path_join("result_%s.txt" % journey), FileAccess.WRITE)
	f.store_string("%s %s\n%s\n" % [verdict, journey, "\n".join(_log)])
	f.close()
	_say("%s %s%s" % [verdict, journey, "" if _failed == "" else ": " + _failed])
	if journey == "promo":
		get_tree().quit()   # ends the Movie Maker recording cleanly


# --- journeys -----------------------------------------------------------------

## 1. Fresh installation -> tutorial -> first completed creature.
func fresh_install() -> void:
	if not check(not Game.progression.data.tutorial_done, "fresh save"): return
	if not await wait_screen("home"): return
	await shot("home")
	if not await tap("PlayButton"): return
	if not await wait_screen("tutorial"): return
	var tut: Control = Game.current_screen()
	await shot("tutorial_1")
	if not await tap_arrow(tut.board, tut.steps()[0].highlight): return
	if not check(tut.is_step_done(), "step 1 done by tapping the free arrow"): return
	if not await tap("NextButton"): return
	var target: String = tut.steps()[1].highlight
	if not await tap_arrow(tut.board, target): return
	if not check(tut.session.board.remaining_count() == 2, "blocked tap moved nothing"): return
	await shot("tutorial_2_blocked")
	for id in tut.steps()[1].level.solution:
		if not await tap_arrow(tut.board, id): return
	if not await tap("NextButton"): return
	for id in tut.steps()[2].level.solution:
		if not await tap_arrow(tut.board, id): return
	if not await tap("NextButton"): return
	if not await wait_screen("level_select"): return
	await shot("level_select")
	if not await tap("PlayButton"): return
	if not await solve_current("forest_drake"): return
	if not await wait_screen("level_complete"): return
	if not check(await results_settled("forest_drake"), "results show time and stars, both saved"): return
	await seconds(1.2)  # let the stars appear
	await shot("results")
	if not await tap("NextButton"): return
	if not await wait_screen("awakening"): return
	if not check(_saved().creatures.forest_drake.unlocked, "unlock on disk before the awakening ends"): return
	await seconds(2.5)
	await shot("awakening")
	if not await wait_for(func(): return Game.current_screen().get("finished") == true, 10.0, "awakening finishes"): return
	await shot("awakening_done")
	if not await tap("ContinueButton"): return
	if not await wait_screen("creature_detail"): return
	await shot("creature_detail")


## 2a. Partial puzzle, then the CI script kills the app.
func partial_a() -> void:
	if not await open_next_puzzle("fern_wyrmling"): return
	var pz: Control = Game.current_screen()
	for id in pz.level.solution.slice(0, 2):
		if not await tap_arrow(pz.board, id): return
	await idle(pz.board)
	var saved: Dictionary = _saved().get("in_progress", {})
	if not check(saved.get("level_id", "") == "fern_wyrmling" and saved.get("removed", []).size() == 2,
			"partial state on disk: %s" % str(saved)): return
	if not check(bool(saved.get("timer_started", false)) and int(saved.get("elapsed_ms", -1)) > 0,
			"timer running and saved: %s" % str(saved)): return
	await shot("partial_before_kill")


## 2b. Relaunch after termination restores the partial puzzle, then finish it.
func partial_b() -> void:
	if not await wait_screen("home"): return
	if not await open_next_puzzle("fern_wyrmling"): return
	var pz: Control = Game.current_screen()
	var total: int = pz.level.arrows.size()
	if not check(pz.session.board.remaining_count() == total - 2,
			"restored %d of %d" % [pz.session.board.remaining_count(), total]): return
	var saved_ms := int(_saved().in_progress.get("elapsed_ms", -1))
	if not check(saved_ms > 0 and pz.session.elapsed_ms() >= saved_ms and pz.session.elapsed_ms() < saved_ms + 5000,
			"timer restored after kill (%d ms saved, %d now)" % [saved_ms, pz.session.elapsed_ms()]): return
	await shot("partial_restored")
	for id in pz.level.solution:
		if pz.session.board.has_arrow(id) and pz.session.board.remaining_ids().has(id):
			if not await tap_arrow(pz.board, id): return
	if not await wait_screen("level_complete"): return
	if not await collect_awakening(): return


## 3. Blocked move -> undo/restart -> successful completion.
func blocked_undo() -> void:
	if not await open_next_puzzle("mossback_drake"): return
	var pz: Control = Game.current_screen()
	var board: PuzzleBoard = pz.session.board
	var blocked := ""
	for id in board.remaining_ids():
		if not board.is_removable(id):
			blocked = id
			break
	if not check(blocked != "", "level starts with a blocked arrow"): return
	var total := board.remaining_count()
	if not await tap_arrow(pz.board, blocked): return
	if not check(board.remaining_count() == total, "blocked tap leaves the board unchanged"): return
	await shot("blocked_message")
	var free_id: String = board.removable_ids()[0]
	if not await tap_arrow(pz.board, free_id): return
	if not check(board.remaining_count() == total - 1, "free arrow exits"): return
	await idle(pz.board)
	if not await tap("UndoButton"): return
	if not check(board.remaining_count() == total and board.remaining_ids().has(free_id), "undo restores it"): return
	await idle(pz.board)
	for id in pz.level.solution.slice(0, 3):
		if not await tap_arrow(pz.board, id): return
	await idle(pz.board)
	if not await tap("RestartButton"): return
	if not check(board.remaining_count() == total, "restart restores every arrow"): return
	if not await solve_current("mossback_drake"): return
	if not await wait_screen("level_complete"): return
	if not await tap("NextButton"): return
	if not await wait_screen("awakening"): return
	if not check(Game.progression.is_creature_unlocked("mossback_drake"), "mossback drake unlocked"): return
	if not await wait_for(func(): return Game.current_screen().get("finished") == true, 30.0, "awakening finishes"): return
	if not await tap("ContinueButton"): return
	if not await wait_screen("creature_detail"): return


## 4. Rewarded hint success, then the ad-unavailable fallback.
func hint_ad() -> void:
	if not await open_next_puzzle("thornclaw_whelp"): return
	var pz: Control = Game.current_screen()
	for i in 3:  # spend the three free hints by following them
		if not await tap("HintButton"): return
		var h: String = pz.board.hint_id()
		if not check(h != "" and pz.session.board.is_removable(h), "free hint %d points at a free arrow" % (i + 1)): return
		if not await tap_arrow(pz.board, h): return
		# The hint only clears once its arrow has left; on a zoomed board a
		# missed touch would leave it showing (and Hint does nothing while
		# a hint is shown), so make sure, retrying the tap once.
		if not await poll(func(): return not pz.session.board.has_arrow(h), 2.0):
			_say("hinted arrow %s still on the board after the tap; tapping again" % h)
			if not await tap_arrow(pz.board, h): return
			if not await wait_for(func(): return not pz.session.board.has_arrow(h), 3.0, "hinted arrow %s leaves (retry)" % h): return
		await idle(pz.board)
	if not check(pz.board.hint_id() == "", "no hint left showing (hint=%s, free=%d, ad=%d)" % [pz.board.hint_id(),
			Game.progression.free_hints_left(pz.level_id), Game.progression.ad_hints_available()]): return
	if not await tap("HintButton"): return
	if not await wait_dialog(pz, "HintSheet"): return
	await shot("hint_sheet")
	if not await tap("WatchAdButton"): return
	if not await wait_for(func(): return pz.board.hint_id() != "", 5.0, "earned hint appears"): return
	if not check(not Game.progression.data.ad_receipts.is_empty(), "receipt saved"): return
	if not check(not _saved().ad_receipts.is_empty(), "receipt on disk"): return
	await shot("ad_hint_shown")
	if not await tap_arrow(pz.board, pz.board.hint_id()): return
	await idle(pz.board)
	# Fallback: the network goes away.
	mock.load_outcome = "offline"
	Game.ads._last_failure_at = -INF
	if Game.ads.reward_state == AdService.RewardState.READY:
		Game.ads.reward_state = AdService.RewardState.IDLE  # drop the preloaded ad so the next load fails
	if not await tap("HintButton"): return
	if not await wait_dialog(pz, "HintSheet"): return
	if pz.find_child("WatchAdButton", true, false) != null:
		if not await tap("WatchAdButton"): return
		if not await wait_dialog(pz, "NoAdSheet"): return
		await shot("no_ad_sheet")
		if not await tap("ReturnToPuzzle"): return
	else:
		if not await tap("KeepPlaying"): return
	if not await wait_for(func(): return Dialog.top(pz) == null, 2.0, "sheet closes"): return
	if not await solve_current("thornclaw_whelp"): return
	if not await wait_screen("level_complete"): return
	if not check(int(Game.current_screen().params.get("stars", 3)) <= 2, "a run with hints earns at most 2 stars"): return
	if not await collect_awakening(): return


## 5. Creature awakening -> skip/replay -> bestiary.
func awakening_replay() -> void:
	if not await reach_home(): return
	if not await tap("BestiaryButton"): return
	if not await wait_screen("bestiary"): return
	await shot("bestiary")
	if not await tap("Tile_forest_drake"): return
	if not await wait_screen("creature_detail"): return
	if not await tap("ReplayAwakening"): return
	if not await wait_screen("awakening"): return
	await seconds(1.3)
	if not await tap("SkipButton"): return
	if not await wait_for(func(): return Game.current_screen().get("finished") == true, 2.0, "skip finishes"): return
	if not await tap("ContinueButton"): return
	if not await wait_screen("creature_detail"): return
	if not check(Game.events.count("creature_unlock") == 0, "replay unlocks nothing"): return
	Game.back()
	if not await wait_screen("bestiary"): return


## 6a. Change sound and reduced motion through the settings UI.
func settings_a() -> void:
	if not await reach_home(): return
	if not await tap("SettingsButton"): return
	if not await wait_screen("settings"): return
	if not check(find("LanguageOption") == null, "no language picker (English only)"): return
	var before: bool = Game.settings().reduce_motion
	if not await tap("Toggle_reduce_motion"): return
	if not check(Game.settings().reduce_motion != before, "reduce motion toggled"): return
	# Touch the far left end of the music slider: volume goes to 0 (muted).
	var slider := find("Slider_music_volume") as HSlider
	if not check(slider != null, "music slider present"): return
	await touch(to_window(slider, Vector2(2.0, slider.size.y * 0.5)))
	if not await wait_for(func(): return Game.settings().music_volume <= 0.001, 2.0, "music muted by touch"): return
	if not check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "Music bus muted"): return
	await shot("settings_changed")


## 6b. After a restart the preferences are still there.
func settings_b() -> void:
	if not await reach_home(): return
	if not check(Game.settings().music_volume <= 0.001, "music mute persisted"): return
	if not check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "Music bus muted after restart"): return
	if not check(Game.settings().reduce_motion == true, "reduce motion persisted"): return
	if not check(TranslationServer.get_locale() == "en", "UI in English"): return
	await shot("home_after_restart")


## 7. (v0.2 §9.3-3) Play a level slowly, replay it faster: best time and
## stars improve; replay slowly again: they do not drop.
func replay_times() -> void:
	if not await open_next_puzzle("dewwing_drake"): return
	var pz: Control = Game.current_screen()
	var par: int = pz.session.par_ms
	if not await solve_paced("dewwing_drake", par * 1.15 / 1000.0): return  # over par: not 3 stars
	if not await wait_screen("level_complete"): return
	var first: Dictionary = Game.current_screen().params
	if not check(int(first.stars) <= 2, "slow first run earns < 3 stars (got %d, %d ms, par %d)" % [int(first.stars), int(first.time_ms), par]): return
	var best1 := Game.progression.best_time_ms("dewwing_drake")
	if not await tap("RetryButton"): return
	if not await solve_current("dewwing_drake"): return
	if not await wait_screen("level_complete"): return
	var fast: Dictionary = Game.current_screen().params
	await seconds(1.2)
	await shot("results_new_record")
	if not check(bool(fast.new_record) and int(fast.stars) == 3, "fast replay: new record and 3 stars (%s)" % str(fast)): return
	var best2 := Game.progression.best_time_ms("dewwing_drake")
	if not check(best2 < best1 and Game.progression.best_stars("dewwing_drake") == 3, "best improved %d -> %d ms" % [best1, best2]): return
	if not await tap("RetryButton"): return
	if not await solve_paced("dewwing_drake", par * 1.15 / 1000.0): return
	if not await wait_screen("level_complete"): return
	if not check(not bool(Game.current_screen().params.new_record), "slow replay is not a record"): return
	if not check(Game.progression.best_time_ms("dewwing_drake") == best2 and Game.progression.best_stars("dewwing_drake") == 3,
			"slow replay lowers nothing"): return
	var saved: Dictionary = _saved().levels.dewwing_drake
	if not check(int(saved.best_time_ms) == best2 and int(saved.best_stars) == 3, "bests on disk"): return
	if not await collect_awakening(): return


## 8. (v0.2 §9.3-4) Mid-puzzle -> Home button -> back: the clock held while
## in the background and the board is intact. (Kill + relaunch: partial_a/b.)
func background_resume() -> void:
	if not await open_next_puzzle("barkhide_wyvern"): return
	var pz: Control = Game.current_screen()
	if not await tap_arrow(pz.board, pz.level.solution[0]): return
	await seconds(1.5)
	var key: String = pz.session.board.state_key()
	_bg = {}
	if not await host_action("home"): return     # script: HOME, wait 8 s, relaunch
	if not await wait_screen("puzzle"): return
	pz = Game.current_screen()
	# The clock is read at the app's own pause and resume notifications (the
	# CI script polls every 2 s, so the app legitimately keeps timing in the
	# foreground until HOME is actually pressed).
	if not check(_bg.has("paused") and _bg.has("resumed"), "pause and resume seen (%s)" % str(_bg)): return
	var away: int = _bg.resumed_at - _bg.paused_at
	var drift: int = _bg.resumed - _bg.paused
	if not check(away >= 5000 and drift <= 300, "timer held in background (%d ms away, clock moved %d ms)" % [away, drift]): return
	if not check(pz.session.board.state_key() == key, "board intact after resume"): return
	await shot("resumed")


## 9. (v0.2 §9.3-9) Rotate mid-puzzle: the game stays portrait, state intact.
func rotate() -> void:
	if not await open_next_puzzle("barkhide_wyvern"): return
	var pz: Control = Game.current_screen()
	var key: String = pz.session.board.state_key()
	var size_before := get_viewport().get_visible_rect().size
	if not await host_action("rotate"): return   # script: landscape for 4 s, back
	await seconds(1.0)
	var size_after := get_viewport().get_visible_rect().size
	if not check(size_after.y > size_after.x and size_after == size_before, "still portrait (%s -> %s)" % [size_before, size_after]): return
	if not check(Game.current_screen_name() == "puzzle" and Game.current_screen().session.board.state_key() == key, "state intact"): return
	if not await solve_current("barkhide_wyvern"): return
	if not await wait_screen("level_complete"): return
	if not await collect_awakening(): return


## 10. (v0.2 §9.3-2) Complete world 1 -> world 2 unlocks. Dragons 1-6 were
## played by taps in earlier journeys (1-4 on desktop); the rest except the
## last are recorded through the real progression rules (to keep the
## emulator run short) and the world's last dragon is solved by taps.
func world_unlock() -> void:
	if not await reach_home(): return
	for l in Game.campaign.levels_in_world("w01"):
		if l != "mistwood_elder" and not Game.progression.is_level_completed(l):
			Game.progression.complete_level(l)
			Game.progression.mark_awakening_seen(l)
	Game.persist()
	if not check(not Game.progression.is_world_unlocked("w02"), "world 2 locked before the last dragon"): return
	if not await open_next_puzzle("mistwood_elder"): return
	if not await solve_current("mistwood_elder"): return
	if not await wait_screen("level_complete"): return
	if not check(Game.progression.is_world_unlocked("w02"), "completing world 1 unlocks world 2"): return
	if not check(_saved().levels.has("mistwood_elder"), "on disk"): return
	if not await collect_awakening(): return
	Game.go("world_select")
	if not await wait_screen("world_select"): return
	await shot("world_select_w02_open")
	if not await tap("World_w02"): return
	if not await wait_screen("level_select"): return
	if not check(Game.current_screen().world_id == "w02", "world 2 opens"): return
	if not check(not (find("Card_heather_drake") as Button).disabled, "its first dragon is playable"): return


## 11. (v0.2 §9.5) Memory settles over 20 level-list / dragon-detail /
## bestiary transitions: each cycle opens a different dragon's full image.
## After a 3-cycle warm-up, static + texture memory stays within 10% of the
## warmed baseline and the node count does not grow.
func memory_transitions() -> void:
	if not await reach_home(): return
	var ids: Array[String] = []
	for w in Game.campaign.worlds.slice(0, 3):
		for l in Game.campaign.levels_in_world(w.id):
			if not Game.progression.is_level_completed(l):
				Game.progression.complete_level(l)
			Game.progression.mark_awakening_seen(Game.campaign.creature_of_level(l))
			ids.append(Game.campaign.creature_of_level(l))
	Game.persist()
	var base := {}
	var peak := {}
	for cycle in 23:
		var world_id: String = Game.campaign.worlds[cycle % 3].id
		Game.go("level_select", {"world_id": world_id})
		if not await wait_screen("level_select"): return
		Game.go("creature_detail", {"creature_id": ids[cycle % ids.size()]})
		if not await wait_screen("creature_detail"): return
		await seconds(0.4)
		Game.go("bestiary")
		if not await wait_screen("bestiary"): return
		await seconds(0.3)
		Game.reset_to("home")
		if not await wait_screen("home"): return
		await frames(10)
		var m := _mem()
		if cycle == 2:
			base = m
			_log.append("memory warmed: %s" % str(m))
		elif cycle > 2:
			for k in m:
				peak[k] = maxf(peak.get(k, 0.0), m[k])
	_log.append("memory peak after 20 transitions: %s" % str(peak))
	_say("MEMORY base=%s peak=%s" % [str(base), str(peak)])
	var total0: float = base.static_mb + base.texture_mb
	var total1: float = peak.static_mb + peak.texture_mb
	if not check(total1 <= total0 * 1.10, "memory within 10%% of warmed baseline (%.1f -> %.1f MB)" % [total0, total1]): return
	if not check(peak.nodes <= base.nodes * 1.10, "no node growth (%d -> %d)" % [base.nodes, peak.nodes]): return


func _mem() -> Dictionary:
	return {
		"static_mb": OS.get_static_memory_usage() / 1048576.0,
		"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
	}


## Asks the CI script for a device action ("home", "rotate") and waits until
## the script reports it done (it creates ACTION_DONE inside the app's files).
func host_action(action: String) -> bool:
	return (await host_action_result(action)) != ""


## Same, returning what the script wrote into ACTION_DONE ("done" when it
## wrote nothing), or "" on timeout (already reported as a failed check).
## The script's UI actions (consent_*, ad_finish, us_optout) write e.g.
## "tapped:Consent", "absent", "closed:back".
func host_action_result(action: String, timeout := 150.0) -> String:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACTION_DONE))
	_say("ACTION %s" % action)
	var end := Time.get_ticks_msec() + int(timeout * 1000)
	while Time.get_ticks_msec() < end and not FileAccess.file_exists(ACTION_DONE):
		await get_tree().process_frame
	if not check(FileAccess.file_exists(ACTION_DONE), "host action %s done" % action):
		return ""
	await frames(2)
	var r := FileAccess.get_file_as_string(ACTION_DONE).strip_edges()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACTION_DONE))
	_log.append("host %s -> %s" % [action, r])
	return r if r != "" else "done"


## Solves the current puzzle waiting `pause_s` seconds after the first tap.
## Promo footage (scripts/record_promo.sh, not run by the CI test matrix): the
## real game played through every scene of the store video with real taps,
## recorded by Movie Maker. "LEGEND_E2E MARK <name> frame=<n>" lines tell the
## editor where each scene is. Progress beyond the played levels is
## fast-forwarded with the same Progression calls world_unlock uses, so later
## worlds and a fuller bestiary can be shown; every screen is the real one.
func promo() -> void:
	# LEGEND_PROMO_SFX_ONLY=1: same take with the music bus muted, so the
	# video editor gets the game's sound effects alone (the short cut mixes
	# the game's own music track back in underneath).
	if OS.get_environment("LEGEND_PROMO_SFX_ONLY") == "1":
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	Game.progression.data.tutorial_done = true
	_promo_complete(["forest_drake", "fern_wyrmling"], 1.3)
	Game.persist()
	if not await reach_home(): return
	await seconds(1.5)
	_mark("home")
	# (3) How to play: a World 1 board, a few taps, one blocked tap, empty board.
	if not await tap("PlayButton"): return
	if not await wait_screen("level_select"): return
	await seconds(0.8)
	if not await tap("Card_mossback_drake"): return
	await seconds(0.5)
	if not await tap("PlayButton"): return
	if not await wait_screen("puzzle"): return
	var pz: Control = Game.current_screen()
	var board: PuzzleBoard = pz.session.board
	await seconds(1.0)
	_mark("play_start")
	var blocked := ""
	for id in board.remaining_ids():
		if not board.is_removable(id):
			blocked = id
			break
	if not check(blocked != "", "World 1 board starts with a blocked arrow"): return
	var taps := 0
	for id in pz.level.solution:
		if not board.remaining_ids().has(id):
			continue
		if taps == 2 and board.remaining_ids().has(blocked) and not board.is_removable(blocked):
			await seconds(0.3)
			_mark("blocked")
			if not await tap_arrow(pz.board, blocked): return
			if not check(board.remaining_ids().has(blocked), "blocked tap moved nothing"): return
			await seconds(1.2)
		if not await tap_arrow(pz.board, id): return
		taps += 1
		await seconds(0.45)
	if not check(board.is_empty(), "board emptied by taps"): return
	_mark("board_empty")
	if not await wait_screen("level_complete"): return
	await seconds(2.5)
	_mark("results_first")
	# (4) The photoreal awakening of that dragon, played to the end.
	if not await tap("NextButton"): return
	if not await wait_screen("awakening"): return
	_mark("awaken_start")
	if not await wait_for(func(): return Game.current_screen().get("finished") == true, 40.0, "awakening finishes"): return
	await seconds(1.5)
	_mark("awaken_end")
	if not await tap("ContinueButton"): return
	if not await wait_screen("creature_detail"): return
	await seconds(1.5)
	# (5) Speed and stars: a fast replay, timer running, results with 3 stars
	# and "New record!".
	Game.reset_to("home")
	if not await wait_screen("home"): return
	if not await tap("PlayButton"): return
	if not await wait_screen("level_select"): return
	if not await tap("Card_mossback_drake"): return
	await seconds(0.5)
	if not await tap("PlayButton"): return
	if not await wait_screen("puzzle"): return
	pz = Game.current_screen()
	await seconds(0.6)
	_mark("replay_start")
	for id in pz.level.solution:
		if pz.session.board.remaining_ids().has(id):
			if not await tap_arrow(pz.board, id): return
	if not await wait_screen("level_complete"): return
	_mark("results_record")
	var res: Dictionary = Game.current_screen().params
	if not check(bool(res.new_record) and int(res.stars) == 3, "replay: new record with 3 stars (%s)" % str(res)): return
	await seconds(3.5)
	_mark("results_record_end")
	# (6) Bestiary filling up, then harder boards from later worlds.
	Game.reset_to("home")
	if not await wait_screen("home"): return
	if not await tap("BestiaryButton"): return
	if not await wait_screen("bestiary"): return
	await seconds(1.0)
	_mark("bestiary_few")
	await seconds(2.0)
	Game.reset_to("home")
	var later: Array[String] = []
	for w in Game.campaign.world_ids():
		var ls := Game.campaign.levels_in_world(w)
		if w == "w10":
			ls = ls.slice(0, ls.size() - 3)   # leave the last dragons to find
		later.append_array(ls)
	_promo_complete(later, 0.9)
	Game.persist()
	if not await wait_screen("home"): return
	if not await tap("BestiaryButton"): return
	if not await wait_screen("bestiary"): return
	await seconds(0.8)
	_mark("bestiary_many")
	var scroll := find("Scroll") as ScrollContainer
	if scroll != null:
		for i in 60:
			scroll.scroll_vertical += 30
			await frames(1)
	await seconds(1.0)
	_mark("bestiary_many_end")
	for pick in [["w05", 4], ["w08", 6], ["w10", 7]]:
		Game.reset_to("home")
		if not await wait_screen("home"): return
		Game.go("world_select")
		if not await wait_screen("world_select"): return
		if not await tap("World_%s" % pick[0]): return
		if not await wait_screen("level_select"): return
		var lid: String = Game.campaign.levels_in_world(pick[0])[pick[1]]
		if not await tap("Card_%s" % lid): return
		await seconds(0.5)
		if not await tap("PlayButton"): return
		if not await wait_screen("puzzle"): return
		pz = Game.current_screen()
		await seconds(0.8)
		_mark("hard_%s" % pick[0])
		var n := 0
		for id in pz.level.solution:
			if n >= 6:
				break
			if pz.session.board.remaining_ids().has(id):
				if not await tap_arrow(pz.board, id): return
				n += 1
				await seconds(0.2)
		await seconds(0.6)
		_mark("hard_%s_end" % pick[0])
	# (1) Hook: a late dragon's awakening replayed from its bestiary page.
	Game.reset_to("home")
	if not await wait_screen("home"): return
	if not await tap("BestiaryButton"): return
	if not await wait_screen("bestiary"): return
	var hook_id: String = Game.campaign.levels_in_world("w10")[6]
	if not await tap("Tile_%s" % Game.campaign.creature_of_level(hook_id)): return
	if not await wait_screen("creature_detail"): return
	if not await tap("ReplayAwakening"): return
	if not await wait_screen("awakening"): return
	_mark("hook_start")
	if not await wait_for(func(): return Game.current_screen().get("finished") == true, 40.0, "hook awakening finishes"): return
	await seconds(1.5)
	_mark("hook_end")
	Game.reset_to("home")
	if not await wait_screen("home"): return
	await seconds(2.0)
	_mark("home_end")


func _mark(scene: String) -> void:
	_say("MARK %s frame=%d" % [scene, Engine.get_frames_drawn()])


## Completes levels as a played run would (first clear + a 1-3 star time) and
## marks each earned awakening as seen. `speed` < 1 beats par (more stars).
func _promo_complete(level_ids: Array, speed: float) -> void:
	for l in level_ids:
		if Game.progression.is_level_completed(l):
			continue
		var r: Dictionary = Game.progression.complete_level(l)
		Game.progression.record_result(l, int(30000 * speed), 3 if speed < 1.0 else 2)
		if r.unlocked_creature != "":
			Game.progression.mark_awakening_seen(r.unlocked_creature)


func solve_paced(level_id: String, pause_s: float) -> bool:
	if not await wait_screen("puzzle"): return false
	var pz: Control = Game.current_screen()
	if not check(pz.level_id == level_id, "puzzle %s" % level_id): return false
	var first := true
	for id in pz.level.solution:
		if pz.session.board.remaining_ids().has(id):
			if not await tap_arrow(pz.board, id): return false
			if first:
				first = false
				await seconds(pause_s)
	return check(pz.session.is_complete(), "%s solved by taps" % level_id)


# --- hotfix 0.3.1 (D-69): play like a person who never pans ---------------------

## Production bug (0.3.0, Samsung Galaxy S26 Ultra, Android 16): Barkhide
## Wyvern opened zoomed with arrow a02 outside the view; after the visible
## arrows the board looked empty and the level never finished. These journeys
## play every World 1 dragon from a fresh save tapping only what is on screen
## (never BoardView.reveal), with Hint when nothing visible is free. CI runs
## them on a 1080x2340 / 450 dpi display. Results, the awakening and the dragon
## page are reached for each dragon; from the 4th on an interstitial is due
## and the level must still complete.
func ads_real_w1_player() -> void:
	await _w1_player()


func w1_player_noads() -> void:
	Game.set_ad_provider(AdProvider.new())   # what the no-ads build uses
	await _w1_player()


func _w1_player() -> void:
	if not await _setup_tutorial_done(): return
	_say("W1 display=%s ads=%s" % [get_viewport().get_visible_rect().size,
		Game.ads.provider.get_script().resource_path.get_file()])
	for l in Game.campaign.levels_in_world("w01"):
		if not await open_next_puzzle(l): return
		if not await play_as_player(l): return
		if not await wait_screen("level_complete", 10.0): return
		if not check(await results_settled(l), "%s: results" % l): return
		_say("W1 %s complete; dragons_since_interstitial=%d %s" % [l, Game.ads.dragons_since_interstitial(), Game.ads.debug_summary()])
		if not await collect_awakening(): return
		Game.reset_to("home")
	check(Game.progression.is_level_completed("mistwood_elder"), "World 1 complete")


## Plays the current puzzle tapping only arrows on screen; Hint when none of
## them is free. Fails (with a screenshot) if the board shows no arrow while
## some remain, or a hint points at an arrow that is not on screen.
func play_as_player(level_id: String) -> bool:
	if not await wait_screen("puzzle"): return false
	var pz: Control = Game.current_screen()
	if not check(pz.level_id == level_id, "puzzle %s" % level_id): return false
	var b: BoardView = pz.board
	_say("W1 %s zoom=%.3f cell=%.1f board=%s" % [level_id, b.zoom, b.cell_size(), b.size])
	await shot("player_" + level_id)
	for _i in pz.session.board.total_count() * 3:
		if pz.session.is_complete():
			return true
		await idle(b)
		var on_screen := 0
		var pick := ""
		for id in pz.session.board.remaining_ids():
			if _on_screen(b, id):
				on_screen += 1
				if pick == "" and pz.session.board.is_removable(id):
					pick = id
		if on_screen == 0:
			await shot("looks_empty_" + level_id)
			return check(false, "%s: board shows no arrow while %d remain %s (zoom %.3f)" % [level_id,
				pz.session.board.remaining_count(), pz.session.board.remaining_ids(), b.zoom])
		if pick == "":
			if not await tap("HintButton"): return false
			await frames(3)
			pick = b.hint_id()
			if pick == "" or not _on_screen(b, pick):
				await shot("hint_off_screen_" + level_id)
				return check(false, "%s: hint '%s' is not on screen" % [level_id, pick])
		if not await tap_arrow(b, pick, true): return false
	return check(pz.session.is_complete(), "%s solved by on-screen taps" % level_id)


func _on_screen(b: BoardView, id: String) -> bool:
	for c in b.session.board.arrow(id).cells:
		if b.is_cell_visible(c):
			return true
	return false


# --- helpers ------------------------------------------------------------------

func _process(delta: float) -> void:
	var screen_name := Game.current_screen_name()
	if _frame_ms.has(screen_name):
		_frame_ms[screen_name].append(delta * 1000.0)


func frame_stats(screen_name: String) -> Dictionary:
	var xs: Array = _frame_ms[screen_name].duplicate()
	if xs.size() > 10:
		xs = xs.slice(5)  # drop the screen's first frames (scene build)
	xs.sort()
	if xs.is_empty():
		return {"n": 0, "p50": 0.0, "p95": 0.0}
	return {"n": xs.size(), "p50": xs[int(xs.size() * 0.5)], "p95": xs[mini(xs.size() - 1, int(xs.size() * 0.95))]}


func _say(msg: String) -> void:
	print("LEGEND_E2E %s" % msg)


func check(ok: bool, what: String) -> bool:
	_log.append(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fail(what)
	return ok


func _fail(what: String) -> void:
	if _failed == "":
		_failed = "%s (screen=%s)" % [what, Game.current_screen_name()]
		_say("STEP FAILED %s" % _failed)
		shot.call_deferred("failure")


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


## Like wait_for, but a timeout is not a failure (for retries).
func poll(cond: Callable, timeout: float) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000)
	while Time.get_ticks_msec() < end:
		if Game.current_screen() != null and cond.call():
			return true
		await get_tree().process_frame
	return false


func wait_for(cond: Callable, timeout: float, what: String) -> bool:
	var start := Time.get_ticks_msec()
	var end := start + int(timeout * 1000)
	while Time.get_ticks_msec() < end:
		if Game.current_screen() != null and cond.call():
			return check(true, "%s (%.1f s, %d fps)" % [what, (Time.get_ticks_msec() - start) / 1000.0, Engine.get_frames_per_second()])
		await get_tree().process_frame
	return check(false, what + " (timeout)")


func wait_screen(screen_name: String, timeout := 5.0) -> bool:
	var ok := await wait_for(func(): return Game.current_screen_name() == screen_name, timeout, "screen " + screen_name)
	await frames(3)  # let layout settle before tapping
	return ok


func wait_dialog(screen: Control, dialog_name: String) -> bool:
	return await wait_for(func():
		var d := Dialog.top(screen)
		return d != null and String(d.name) == dialog_name, 3.0, "dialog " + dialog_name)


func idle(board: BoardView) -> void:
	var w: WeakRef = weakref(board)
	var end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < end:
		var b = w.get_ref()
		if b == null or not b.is_animating():
			return
		await get_tree().process_frame


## Visible control by name in the top dialog or the current screen.
func find(node_name: String) -> Control:
	var screen := Game.current_screen()
	if screen == null:
		return null
	var d := Dialog.top(screen)
	if d != null:
		var in_dialog := d.find_child(node_name, true, false) as Control
		if in_dialog != null:
			return in_dialog
	return screen.find_child(node_name, true, false) as Control


## A finger tap on the middle of a control.
func tap(node_name: String) -> bool:
	var c := find(node_name)
	if not check(c != null and c.is_visible_in_tree(), "find %s" % node_name):
		return false
	if c is BaseButton and not check(not c.disabled, "%s enabled" % node_name):
		return false
	# Wait until layout and any open animation have settled: the same window
	# rect on 3 consecutive frames (max 2 s). Run 47287091265 tapped a fresh
	# Home's Settings link and a sliding-in hint sheet too early, so the
	# touch missed and nothing happened.
	var w: WeakRef = weakref(c)
	var last := Rect2()
	var same := 0
	var end := Time.get_ticks_msec() + 2000
	while same < 3 and Time.get_ticks_msec() < end:
		await frames(1)
		var cc = w.get_ref()
		if cc == null:
			return check(false, "%s still on screen" % node_name)
		var r := Rect2(to_window(cc, Vector2.ZERO), cc.size)
		same = same + 1 if r == last and r.size.x > 0.0 and r.size.y > 0.0 else 0
		last = r
	var scroll := _scroll_parent(c)
	if scroll != null:
		scroll.ensure_control_visible(c)
		await frames(2)
	await touch(to_window(c, c.size * 0.5))
	return check(true, "tap %s" % node_name)


## as_player: never pans; taps a cell of the arrow that is on screen.
func tap_arrow(board: BoardView, id: String, as_player := false) -> bool:
	if not check(board.session.board.remaining_ids().has(id), "arrow %s on board" % id):
		return false
	await idle(board)
	var cells := board.session.board.arrow(id).cells
	var cell: Vector2i = cells[cells.size() / 2]
	if as_player:
		var seen := cells.filter(func(c): return board.is_cell_visible(c))
		if not check(not seen.is_empty(), "arrow %s on screen" % id):
			return false
		cell = seen[seen.size() / 2]
	elif not board.is_cell_visible(cell):
		board.reveal(id)  # zoomed board: bring the arrow into view first
		await frames(2)
	var local := board.cell_center(cell)
	# Record what the board itself receives: when it processed the press and
	# the release, and whether it turned them into a tap. A tap the board
	# drops fails here, at the tap, instead of later at a disabled button.
	var seen := {"down": -1.0, "up": -1.0, "down_f": 0, "up_f": 0, "tapped": ""}
	var on_input := func(e: InputEvent) -> void:
		if e is InputEventScreenTouch:
			var k := "down" if e.pressed else "up"
			seen[k] = Time.get_ticks_usec() / 1000000.0
			seen[k + "_f"] = Engine.get_process_frames()
	var on_tap := func(tid: String) -> void: seen.tapped = tid
	board.gui_input.connect(on_input)
	board.arrow_tapped.connect(on_tap)
	await touch(to_window(board, local))
	if is_instance_valid(board):
		board.gui_input.disconnect(on_input)
		board.arrow_tapped.disconnect(on_tap)
	var held: float = seen.up - seen.down if seen.up >= 0.0 and seen.down >= 0.0 else -1.0
	var held_frames: int = seen.up_f - seen.down_f
	_tap_stats.n += 1
	_tap_stats.max_held = maxf(_tap_stats.max_held, held)
	return check(seen.tapped == id, "tap %s reached the board as a tap (board saw press->release %.3f s over %d frames, emitted '%s')" % [id, held, held_frames, seen.tapped])


## Control-local point -> window pixels (what a finger reports), including the
## canvas_items stretch scale/offset of the root viewport.
func to_window(c: CanvasItem, local: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * (c.get_global_transform_with_canvas() * local)


func touch(screen_pos: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = screen_pos
	down.pressed = true
	Input.parse_input_event(down)
	await frames(2)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = screen_pos
	up.pressed = false
	Input.parse_input_event(up)
	await frames(3)


func key_action(action: String) -> void:
	for pressed in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		Input.parse_input_event(e)
		await frames(2)


func _scroll_parent(c: Node) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


## From Home: Play -> level select (which preselects the next level) -> Play.
## Home, as a player reaches it. On the emulator the save carries over between
## journeys, and an earlier journey may have finished a level without watching
## its awakening; the app then (correctly) replays that awakening at launch.
## Watch it out, as a player would, before going on.
func reach_home() -> bool:
	var end := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < end and Game.current_screen_name() not in ["home", "awakening"]:
		await frames(5)
	if Game.current_screen_name() == "awakening":
		_say("launch replays a pending awakening (%s)" % Game.current_screen().creature_id)
		await seconds(1.2)
		if Game.current_screen().get("finished") != true:
			if not await tap("SkipButton"): return false
		if not await wait_for(func(): return Game.current_screen().get("finished") == true, 3.0, "pending awakening finished"): return false
		if not await tap("ContinueButton"): return false
		await seconds(0.5)
		Game.reset_to("home")
	return await wait_screen("home")


func open_next_puzzle(level_id: String) -> bool:
	if not await reach_home(): return false
	if not await tap("PlayButton"): return false
	if not await wait_screen("level_select"): return false
	if not await tap("PlayButton"): return false
	if not await wait_screen("puzzle"): return false
	return check(Game.current_screen().level_id == level_id, "next level is %s (got %s)" % [level_id, Game.current_screen().level_id])


## Taps the remaining arrows of the current puzzle in recorded-solution order.
func solve_current(level_id: String) -> bool:
	if not await wait_screen("puzzle"): return false
	var pz: Control = Game.current_screen()
	if not check(pz.level_id == level_id, "puzzle %s" % level_id): return false
	await shot("puzzle_" + level_id)
	for id in pz.level.solution:
		if pz.session.board.remaining_ids().has(id):
			if not await tap_arrow(pz.board, id): return false
	return check(pz.session.is_complete(), "%s solved by taps" % level_id)


## Results -> Next -> the earned awakening -> skip -> continue. One puzzle
## awakens its dragon (v0.2), so a journey that ends on results would leave
## an awakening pending and the next launch would open it instead of Home.
func collect_awakening() -> bool:
	if not await tap("NextButton"): return false
	if not await wait_screen("awakening"): return false
	await seconds(1.2)
	if Game.current_screen().get("finished") != true:   # reduced motion may already be done
		if not await tap("SkipButton"): return false
	if not await wait_for(func(): return Game.current_screen().get("finished") == true, 3.0, "awakening finished"): return false
	if not await tap("ContinueButton"): return false
	return await wait_screen("creature_detail")


## The results screen shows this run's time and stars and they match the save.
func results_ok(level_id: String) -> bool:
	return results_problem(level_id) == ""


## Why the results screen does not (yet) show this run's time and stars, or
## does not match the save; "" when everything is right.
func results_problem(level_id: String) -> String:
	var r: Control = Game.current_screen()
	if r == null or Game.current_screen_name() != "level_complete":
		return "not on results (screen=%s)" % Game.current_screen_name()
	var t := r.find_child("TimeLabel", true, false) as Label
	var st := r.find_child("Stars", true, false) as StarRow
	if t == null or st == null:
		return "TimeLabel=%s Stars=%s" % [t, st]
	if t.text == "":
		return "empty time label"
	var rec: Dictionary = _saved().levels.get(level_id, {})
	if st.earned < 1 or int(rec.get("best_stars", 0)) < st.earned or int(rec.get("best_time_ms", -1)) < 0:
		return "stars shown %d, saved %s; %s" % [st.earned, str(rec), _save_forensics(level_id)]
	return ""


## Where the save on disk came from and what is next to it (for a mismatch
## between the screen and the file).
func _save_forensics(level_id: String) -> String:
	var path: String = Game.repository.path
	var loaded := SaveRepository.new(path).load_save()
	var files: Array[String] = []
	var dir := DirAccess.open(path.get_base_dir())
	if dir != null:
		for f in dir.get_files():
			if f.begins_with(path.get_file()):
				var fa := FileAccess.open(path.get_base_dir().path_join(f), FileAccess.READ)
				files.append("%s=%d" % [f, fa.get_length() if fa != null else -1])
	return "source=%s problems=%s files=%s last_persist_error=%d in_memory=%s" % [
		loaded.get("source"), str(loaded.get("problems")), ",".join(files),
		Game.last_persist_error, str(Game.progression.data.levels.get(level_id, {}))]


## Results check that allows a slow device a moment to build the screen, and
## logs exactly what was wrong if it never becomes right (same conditions).
func results_settled(level_id: String) -> bool:
	var end := Time.get_ticks_msec() + 3000
	var why := results_problem(level_id)
	while why != "" and Time.get_ticks_msec() < end:
		await get_tree().process_frame
		why = results_problem(level_id)
	if why != "":
		_log.append("results problem: " + why)
		_say("RESULTS %s" % why)
	return why == ""


func _saved() -> Dictionary:
	return SaveRepository.new(Game.repository.path).load_save().data


func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_shots += 1
	img.save_png(OUT_DIR.path_join("%s_%02d_%s.png" % [journey, _shots, label]))


# --- 0.3.0 ads journeys (docs/ADS_V0_3.md §6, D-62, D-63) ---------------------

## Fresh data, tutorial marked done through the real progression API (the
## tutorial itself is covered by fresh_install), Home.
func _setup_tutorial_done() -> bool:
	if not await reach_home(): return false
	Game.progression.data.tutorial_done = true
	Game.persist()
	return true


## Opens a dragon's level directly from Home's flow (level select of world 1).
func _open_level(level_id: String) -> bool:
	return await open_next_puzzle(level_id)


## Results -> Next -> awakening (skip) -> Continue -> the dragon page. Returns
## on the creature page reached from a fresh awakening.
func _to_dragon_page() -> bool:
	return await collect_awakening()


## Spends the three free hints by following them (as hint_ad does).
func _spend_free_hints(pz: Control) -> bool:
	for i in 3:
		if not await tap("HintButton"): return false
		var h: String = pz.board.hint_id()
		if not check(h != "" and pz.session.board.is_removable(h), "free hint %d points at a free arrow" % (i + 1)): return false
		if not await tap_arrow(pz.board, h): return false
		if not await poll(func(): return not pz.session.board.has_arrow(h), 2.0):
			if not await tap_arrow(pz.board, h): return false
			if not await wait_for(func(): return not pz.session.board.has_arrow(h), 3.0, "hinted arrow %s leaves (retry)" % h): return false
		await idle(pz.board)
	return check(pz.board.hint_id() == "", "free hints spent")


func _wait_consent(timeout := 60.0) -> bool:
	return await wait_for(func(): return Game.ads.consent.state in [ConsentService.State.READY, ConsentService.State.ERROR],
		timeout, "UMP consent answered")


## Adds the ad service and consent state to the step log (on failures).
func _diag() -> void:
	_log.append("ads: " + Game.ads.debug_summary())
	_log.append("consent: " + _consent_summary())
	var d := Dialog.top(Game.current_screen()) if Game.current_screen() != null else null
	_log.append("screen=%s dialog=%s" % [Game.current_screen_name(), "" if d == null else String(d.name)])


func _consent_summary() -> String:
	var c: ConsentService = Game.ads.consent
	return "status=%s can_request_ads=%s privacy_options_required=%s gdpr_applies=%d tcf_purpose_1='%s' state=%d error='%s'" % [
		c.status, c.can_request_ads, c.privacy_options_required, c.gdpr_applies, c.tcf_purpose_1, c.state, c.last_error]


## The game stays playable: open a puzzle and remove one free arrow.
func _still_playable(level_id: String) -> bool:
	Game.reset_to("home")
	if not await _open_level(level_id): return false
	var pz: Control = Game.current_screen()
	var free_id: String = pz.session.board.removable_ids()[0]
	var n: int = pz.session.board.remaining_count()
	if not await tap_arrow(pz.board, free_id): return false
	return check(pz.session.board.remaining_count() == n - 1, "puzzle playable (arrow removed)")


func _open_privacy_options() -> bool:
	Game.reset_to("home")
	if not await tap("SettingsButton"): return false
	if not await wait_screen("settings"): return false
	return await tap("PrivacyOptions")


## T1 + T2, EEA: the GDPR form appears at first launch; accept; the game is
## playable; Settings -> Privacy options reopens the form; decline there.
func ads_real_consent_eea() -> void:
	await _consent_eea(true)


## T1 + T2, EEA: decline at first launch; playable; reopen and accept.
func ads_real_consent_eea_decline() -> void:
	await _consent_eea(false)


func _consent_eea(accept_first: bool) -> void:
	if not await _setup_tutorial_done(): return
	var first := "consent_accept" if accept_first else "consent_decline"
	var r := await host_action_result(first, 240.0)
	if not check(r.begins_with("tapped:") and not r.contains("still_open"), "GDPR consent form appeared at launch and was answered (%s)" % r): return
	if not await _wait_consent(): return
	if not await wait_for(func(): return Game.ads.consent.updates >= 1 and Game.ads.consent.status == "obtained", 20.0, "consent obtained"): return
	_log.append("after first answer: " + _consent_summary())
	if not check(Game.ads.consent.gdpr_applies == 1, "GDPR applies (EEA debug geography): " + _consent_summary()): return
	var want_first := "1" if accept_first else "0"
	if not check(Game.ads.consent.tcf_purpose_1 == want_first, "TCF purpose 1 = %s after %s" % [want_first, first]): return
	if not check(Game.ads.consent.privacy_options_required, "privacy options entry required in the EEA"): return
	await shot("consent_eea_after_first")
	if not await _still_playable("forest_drake"): return
	var before := Game.ads.consent.updates
	if not await _open_privacy_options(): return
	var second := "consent_decline" if accept_first else "consent_accept"
	r = await host_action_result(second, 240.0)
	if not check(r.begins_with("tapped:") and not r.contains("still_open"), "Settings -> Privacy options reopened the consent form (%s)" % r): return
	if not await wait_for(func(): return Game.ads.consent.updates > before, 20.0, "consent updated after the form"): return
	var want_second := "0" if accept_first else "1"
	if not check(Game.ads.consent.tcf_purpose_1 == want_second, "choice changed from Settings: purpose 1 = %s (%s)" % [want_second, _consent_summary()]): return
	if not check(Game.current_screen_name() == "settings", "back on Settings after the form"): return
	if not await _still_playable("forest_drake"): return


## T3: outside the EEA and regulated US states no form appears; ads allowed;
## Privacy options shows the game's own privacy page.
func ads_real_consent_other() -> void:
	if not await _setup_tutorial_done(): return
	if not await _wait_consent(): return
	var r := await host_action_result("consent_absent")
	if not check(r == "absent", "no consent form outside regulated regions (%s)" % r): return
	_log.append(_consent_summary())
	if not check(Game.ads.consent.status == "not_required" and Game.ads.consent.can_request_ads, "consent not required, ads allowed: " + _consent_summary()): return
	if not check(Game.ads.consent.gdpr_applies != 1, "GDPR does not apply"): return
	if not await _still_playable("forest_drake"): return
	if not await _open_privacy_options(): return
	if not await wait_screen("privacy"): return
	await shot("privacy_page_other")


## T4: regulated US state: no form at launch; Settings -> Privacy options
## opens Google's US opt-out form; the game stays playable.
func ads_real_consent_us() -> void:
	if not await _setup_tutorial_done(): return
	if not await _wait_consent(): return
	var r := await host_action_result("consent_absent")
	if not check(r == "absent", "no consent form at launch in a US state (%s)" % r): return
	_log.append(_consent_summary())
	if not check(Game.ads.consent.can_request_ads, "ads allowed: " + _consent_summary()): return
	if not check(Game.ads.consent.privacy_options_required, "US state: privacy options entry required: " + _consent_summary()): return
	if not await _still_playable("forest_drake"): return
	var closed := [false]
	Game.ads.provider.privacy_options_closed.connect(func(): closed[0] = true)
	if not await _open_privacy_options(): return
	r = await host_action_result("us_optout")
	if not check(r.begins_with("seen:"), "US privacy (opt-out) form opened from Settings (%s)" % r): return
	if not check(r.contains(">closed:"), "US privacy form closed by the player (%s)" % r): return
	if not await wait_for(func(): return closed[0], 30.0, "privacy options form closed"): return
	if not check(Game.current_screen_name() == "settings", "back on Settings"): return


## T5, T7, T8 with a real Google TEST rewarded ad: the hint is granted
## exactly once, the timer holds during the ad, and backgrounding the app
## during a second ad changes nothing.
func ads_real_rewarded() -> void:
	if not await _setup_tutorial_done(): return
	if not await _wait_consent(): return
	if not check(Game.ads.consent.can_request_ads, "ads allowed: " + _consent_summary()): return
	var granted := [0]
	Game.ads.hint_granted.connect(func(_pid): granted[0] += 1)
	if not await _open_level("forest_drake"): return
	var pz: Control = Game.current_screen()
	# Puzzle time at the exact moments the ad starts and ends (in-app signals;
	# the host only notices the app is back a uiautomator dump later, run
	# 47291412765, so wall-clock windows around the host action over-count).
	var at := {"start": -1, "end": -1}
	Game.ads.fullscreen_started.connect(func(): at.start = pz.session.elapsed_ms())
	Game.ads.fullscreen_ended.connect(func(): at.end = pz.session.elapsed_ms())
	if not await _spend_free_hints(pz): return
	var results := []
	Game.ads.rewarded_result.connect(func(res): results.append(res))
	for round_i in 2:
		at.start = -1   # before the tap: the ad may start inside the tap (run 47295881394)
		at.end = -1
		var receipts_before: int = Game.progression.data.ad_receipts.size()
		var granted_before: int = granted[0]
		results.clear()
		if not await tap("HintButton"): return
		if not await wait_dialog(pz, "HintSheet"): return
		if not await tap("WatchAdButton"): return
		if not await wait_for(func(): return Game.ad_fullscreen, 60.0, "test rewarded ad on screen (round %d)" % (round_i + 1)): return
		if round_i == 1:
			if not await host_action("home"): return   # T7: background during the ad, then back
		var r := await host_action_result("ad_finish", 180.0)
		if not check(r.begins_with("closed:"), "test rewarded ad closed (%s)" % r): return
		if not await wait_for(func(): return not Game.ad_fullscreen, 20.0, "back in the game after the ad"): return
		var held: int = int(at.end) - int(at.start)
		if not check(int(at.start) >= 0 and int(at.end) >= 0 and held <= SpeedTimer.MAX_TICK_MS,
			"timer held during the ad: %d ms at start, %d ms at end (+%d ms, max one %d ms tick)" % [at.start, at.end, held, SpeedTimer.MAX_TICK_MS]): return
		var after_ad: int = pz.session.elapsed_ms()
		await seconds(2.0)
		if not check(pz.session.elapsed_ms() > after_ad, "timer runs again after the ad"): return
		var got: int = granted[0] - granted_before
		var receipts: int = Game.progression.data.ad_receipts.size() - receipts_before
		_log.append("round %d: ad_finish=%s result=%s granted=+%d receipts=+%d" % [round_i + 1, r, str(results), got, receipts])
		if round_i == 0:
			# T5: watched to the end -> exactly one hint, one receipt, on disk.
			if not check(got == 1 and receipts == 1 and results == ["rewarded"], "watched ad: exactly one hint and one receipt (+%d, +%d, %s)" % [got, receipts, str(results)]): return
		else:
			# T7: backgrounded during the ad. Returning through the launcher
			# may end the ad (Android clears it): then no reward. Either way
			# never more than one, and grant == receipt == the SDK's verdict.
			var want := 1 if results == ["rewarded"] else 0
			if not check(results.size() == 1 and got == want and receipts == want, "after backgrounding: one result (%s), hint +%d = receipt +%d = %d" % [str(results), got, receipts, want]): return
		if not check(_saved().ad_receipts.size() == receipts_before + receipts, "receipts on disk match"): return
		if got == 1:
			if not await wait_for(func(): return pz.board.hint_id() != "", 5.0, "earned hint shown"): return
			await shot("real_rewarded_%d" % (round_i + 1))
			if not await tap_arrow(pz.board, pz.board.hint_id()): return
			await idle(pz.board)
	if not await solve_current("forest_drake"): return
	if not await wait_screen("level_complete"): return
	if not await _to_dragon_page(): return


## T10 with a real Google TEST interstitial: three dragons recorded through
## the real progression rules, the 4th solved by taps; after 120 s from
## launch, Continue on its page shows the interstitial; the next puzzle opens
## with the timer not started.
func ads_real_interstitial() -> void:
	if not await _setup_tutorial_done(): return
	for l in ["forest_drake", "fern_wyrmling", "mossback_drake"]:
		Game.progression.complete_level(l)
		Game.progression.mark_awakening_seen(l)
	Game.persist()
	if not check(Game.progression.ad_dragons_since_interstitial() == 3, "3 first-time dragons counted"): return
	if not await _wait_consent(): return
	if not await _open_level("thornclaw_whelp"): return
	if not await solve_current("thornclaw_whelp"): return
	if not await wait_screen("level_complete"): return
	if not check(Game.progression.ad_dragons_since_interstitial() == 4, "4th first-time dragon -> due"): return
	if not await _to_dragon_page(): return
	if not await wait_for(func(): return Game.ads.interstitial_ready(), 60.0, "test interstitial loaded"): return
	var wait := RemoteConfig.SECONDS_AFTER_LAUNCH + 3.0 - (Game.ads._now() - Game.ads.interstitials.launched_at)
	if wait > 0.0:
		_log.append("waiting %.0f s for the 120 s launch gate" % wait)
		await seconds(wait)
	if not await tap("ContinueButton"): return
	if not await wait_for(func(): return Game.ad_fullscreen, 10.0, "interstitial on screen after Continue"): return
	if not check(_saved().ads.dragons_since_interstitial == 0, "counter reset on disk"): return
	var r := await host_action_result("ad_finish", 120.0)
	if not check(r.begins_with("closed:"), "test interstitial closed (%s)" % r): return
	if not await wait_for(func(): return not Game.ad_fullscreen, 20.0, "back in the game"): return
	if not await wait_screen("puzzle"): return
	if not check(Game.current_screen().session.elapsed_ms() == 0, "next puzzle's timer not started by the ad"): return
	await shot("after_real_interstitial")


## T10, T11, T15 (part 1, mock provider, own clean data): three first-time
## dragons by taps, Continue after each -> no interstitial; replays never
## count; the counter (3) is on disk before the app is killed.
func cadence_a() -> void:
	if not await _setup_tutorial_done(): return
	Game.ads.interstitials.launched_at = -1000.0   # launch gate: unit tests + ads_real_interstitial
	# Continue on a fresh dragon's page opens the next puzzle itself (run
	# 47284444469: the journey must not go back to Home between dragons).
	var order := ["forest_drake", "fern_wyrmling", "mossback_drake", "thornclaw_whelp"]
	if not await _open_level(order[0]): return
	for i in 3:
		var l: String = order[i]
		if not await solve_current(l): return
		if not await wait_screen("level_complete"): return
		if not await _to_dragon_page(): return
		if not await tap("ContinueButton"): return
		if not await wait_screen("puzzle"): return
		if not check(Game.current_screen().level_id == order[i + 1], "Continue opened the next puzzle %s (got %s)" % [order[i + 1], Game.current_screen().level_id]): return
		if not check(mock.count("show_interstitial") == 0, "no interstitial after first-time dragon %d" % (i + 1)): return
		if not check(Game.progression.ad_dragons_since_interstitial() == i + 1, "counter %d" % (i + 1)): return
	# Replays (Retry from results, Results -> Next) never count.
	Game.reset_to("home")
	Game.go("puzzle", {"level_id": "forest_drake"})
	for k in 2:
		if not await solve_current("forest_drake"): return
		if not await wait_screen("level_complete"): return
		if not await tap("RetryButton"): return
	if not check(Game.progression.ad_dragons_since_interstitial() == 3, "replays do not count"): return
	if not check(mock.count("show_interstitial") == 0, "no interstitial from replays"): return
	Game.reset_to("home")
	if not check(int(_saved().ads.dragons_since_interstitial) == 3, "counter 3 on disk before the kill"): return


## T10, T12, T15 (part 2, after a kill): the counter came back from disk;
## the 4th first-time dragon shows the interstitial at Continue; a due ad
## within 180 s of the last full-screen ad is skipped and stays due; once
## 180 s have passed it shows at the next slot (Results -> Next).
func cadence_b() -> void:
	if not await reach_home(): return
	Game.ads.interstitials.launched_at = -1000.0
	if not check(Game.progression.ad_dragons_since_interstitial() == 3, "counter restored from disk after kill (3)"): return
	if not await _open_level("thornclaw_whelp"): return
	if not await solve_current("thornclaw_whelp"): return
	if not await wait_screen("level_complete"): return
	if not await _to_dragon_page(): return
	if not await wait_for(func(): return Game.ads.interstitial_ready(), 5.0, "interstitial preloaded"): return
	if not await tap("ContinueButton"): return
	if not await wait_for(func(): return mock.count("show_interstitial") == 1, 3.0, "interstitial after the 4th first-time dragon"): return
	if not check(int(_saved().ads.dragons_since_interstitial) == 0, "counter reset on disk"): return
	if not await wait_screen("puzzle"): return
	if not check(Game.current_screen().session.elapsed_ms() == 0, "timer not started"): return
	# Four more first-time dragons right away: due again, but < 180 s since the
	# last full-screen ad -> skipped, stays due.
	Game.reset_to("home")
	for l in ["dewwing_drake", "barkhide_wyvern", "lichen_serpent"]:
		if not check(Game.campaign.creature_of_level(l) != "", "%s exists" % l): return
		Game.progression.complete_level(l)
		Game.progression.mark_awakening_seen(l)
	Game.persist()
	var eighth := ""
	for l in Game.campaign.levels_in_world("w01"):
		if not Game.progression.is_level_completed(l) and Game.progression.is_level_unlocked(l):
			eighth = l
			break
	if not check(eighth != "", "an 8th dragon is open"): return
	if not await _open_level(eighth): return
	if not await solve_current(eighth): return
	if not await wait_screen("level_complete"): return
	if not await _to_dragon_page(): return
	if not await poll(func(): return Game.ads.interstitial_ready(), 5.0): pass
	if not await tap("ContinueButton"): return
	await seconds(0.5)
	if not check(mock.count("show_interstitial") == 1, "skipped: < 180 s since the last full-screen ad"): return
	if not check(Game.progression.ad_dragons_since_interstitial() == 4, "still due (4)"): return
	# 180 s later (the policy clock is moved, not the device clock): the next
	# slot shows it. Replay a dragon: Results -> Next is a slot.
	Game.ads.interstitials.last_fullscreen_at -= RemoteConfig.HARD_MIN_SECONDS_BETWEEN_FULLSCREEN + 1
	Game.reset_to("home")
	Game.go("puzzle", {"level_id": "forest_drake"})
	if not await solve_current("forest_drake"): return
	if not await wait_screen("level_complete"): return
	if not check(Game.progression.ad_dragons_since_interstitial() == 4, "replay does not count"): return
	if not await wait_for(func(): return Game.ads.interstitial_ready(), 5.0, "interstitial loaded"): return
	if not await tap("NextButton"): return
	if not await wait_for(func(): return mock.count("show_interstitial") == 2, 3.0, "shown at Results -> Next once 180 s passed"): return
	if not check(Game.progression.ad_dragons_since_interstitial() == 0, "counter reset"): return
