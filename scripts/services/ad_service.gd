class_name AdService
extends RefCounted
## Rewarded-hint state machine, consent gating and interstitial pacing
## (spec §16; 0.3.0 cadence D-63: every 4 first-time dragons). Lives in the Game autoload so callbacks never depend on a
## screen that may have been freed; screens only listen to its signals.
##
## Rewarded: IDLE -> LOADING -> READY -> SHOWING -> REWARDED | DISMISSED -> IDLE
##           LOADING/SHOWING -> FAILED (retry allowed after a short cooldown)
## A hint is granted only from the SDK's earned-reward callback, exactly once
## per presentation id (persisted receipt). Duplicate, late or unknown
## callbacks are harmless. Dismissal and failures never grant or consume hints.

signal reward_state_changed(state: int)
signal rewarded_result(result: String)    # rewarded, dismissed, no_fill, offline, failed
signal hint_granted(presentation_id: String)
signal fullscreen_started
signal fullscreen_ended

enum RewardState { IDLE, LOADING, READY, SHOWING, REWARDED, DISMISSED, FAILED }

var provider: AdProvider
var config: AdConfig
var limits := RemoteConfig.new()
var consent: ConsentService
var interstitials: InterstitialPolicy
var progression: Progression
## Optional hooks. Left empty by default: a lambda stored here would capture
## `self` and keep this RefCounted alive forever (reference cycle).
var persist := Callable()
var events: EventLog
var clock := Callable()
var debug_build := OS.is_debug_build()

var reward_state := RewardState.IDLE
var _show_when_ready := false
var _current_pid := ""
var _issued := {}            # presentation ids started this launch
var _counter := 0
var _nonce := ""
var _initialized := false
var _last_failure_at := -INF
var _interstitial_ready := false
## Last load error per format ("code: message"), for logs and E2E diagnostics.
var last_rewarded_error := ""
var last_interstitial_error := ""
var _interstitial_loading := false
var _fullscreen := false
var _dragons_before_show := 0


func _init(p_provider: AdProvider, p_config: AdConfig, p_progression: Progression, p_events: EventLog) -> void:
	provider = p_provider
	config = p_config
	progression = p_progression
	events = p_events
	consent = ConsentService.new(provider)
	consent.changed.connect(_on_consent_changed)
	interstitials = InterstitialPolicy.new(limits, config.restricted())
	_nonce = "%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi() % 100000]
	provider.initialized.connect(_on_initialized)
	provider.rewarded_loaded.connect(_on_loaded)
	provider.rewarded_load_failed.connect(_on_load_failed)
	provider.rewarded_earned.connect(_on_earned)
	provider.rewarded_closed.connect(_on_closed)
	provider.rewarded_show_failed.connect(_on_show_failed)
	provider.interstitial_loaded.connect(_on_interstitial_loaded)
	provider.interstitial_load_failed.connect(_on_interstitial_load_failed)
	provider.interstitial_closed.connect(_on_interstitial_done)
	provider.interstitial_show_failed.connect(_on_interstitial_show_failed)


## Called once at boot. Never blocks: consent answers arrive later.
func start() -> void:
	interstitials.launched_at = _now()
	if not config_usable():
		return
	provider.configure(config.to_provider_dict())
	consent.request_update()


## Test IDs only in debug builds; release builds need a valid owner config.
func config_usable() -> bool:
	if config.is_test:
		return debug_build
	return config.release_errors().is_empty()


func ads_permitted() -> bool:
	return provider.is_available() and config_usable() and consent.can_request_ads


func rewarded_available() -> bool:
	return ads_permitted() and limits.rewarded_enabled


func is_busy() -> bool:
	return reward_state in [RewardState.LOADING, RewardState.SHOWING, RewardState.REWARDED]


func retry_wait() -> float:
	if reward_state != RewardState.FAILED:
		return 0.0
	return maxf(0.0, RemoteConfig.RETRY_COOLDOWN_SECONDS - (_now() - _last_failure_at))


## Player chose "Watch an ad for a hint". Returns started / busy / cooldown /
## unavailable. Repeat taps while loading or showing are ignored.
func watch_for_hint() -> String:
	if not rewarded_available():
		return "unavailable"
	# A quiet background preload still loading: the player's tap turns it into
	# a requested show (loading sheet, then the ad). Before 0.3.0 this returned
	# "busy" and the tap did nothing (real SDK, CI run 47291412765, API 34).
	if reward_state == RewardState.LOADING and not _show_when_ready:
		_show_when_ready = true
		return "started"
	if is_busy():
		return "busy"
	if reward_state == RewardState.READY:
		_show_rewarded()
		return "started"
	if retry_wait() > 0.0:
		return "cooldown"
	_show_when_ready = true
	_load_rewarded()
	return "started"


## The player backed out while the ad was loading: keep the load (it may be
## used later) but do not pop it up uninvited.
func cancel_pending_show() -> void:
	_show_when_ready = false


## Loads quietly so a later tap can show at once.
func preload_rewarded() -> void:
	if rewarded_available() and reward_state == RewardState.IDLE:
		_show_when_ready = false
		_load_rewarded()


func _load_rewarded() -> void:
	_set_state(RewardState.LOADING)
	provider.load_rewarded()


func _show_rewarded() -> void:
	_counter += 1
	_current_pid = "rw-%s-%d" % [_nonce, _counter]
	_issued[_current_pid] = true
	_show_when_ready = false
	_set_state(RewardState.SHOWING)
	interstitials.on_fullscreen_ad(_now())
	_begin_fullscreen()
	provider.show_rewarded(_current_pid)


func _on_consent_changed() -> void:
	if consent.can_request_ads and not _initialized and config_usable():
		_initialized = true
		provider.initialize()


func _on_initialized() -> void:
	preload_rewarded()
	_preload_interstitial_if_due_soon()


func _on_loaded() -> void:
	if reward_state != RewardState.LOADING:
		return  # duplicate or stale callback
	_set_state(RewardState.READY)
	if _show_when_ready:
		_show_rewarded()


func _on_load_failed(code: String, message: String) -> void:
	last_rewarded_error = "%s: %s" % [code, message]
	if reward_state != RewardState.LOADING:
		return
	var was_requested := _show_when_ready
	_show_when_ready = false
	_last_failure_at = _now()
	_set_state(RewardState.FAILED)
	var result := "offline" if code == "network" else ("no_fill" if code == "no_fill" else "failed")
	_log(result)
	if was_requested:
		rewarded_result.emit(result)


func _on_earned(pid: String) -> void:
	if not _issued.has(pid):
		return  # not a presentation we started
	if progression.grant_ad_hint(pid):
		if persist.is_valid():
			persist.call()
		_log("rewarded")
		hint_granted.emit(pid)
	if pid == _current_pid and reward_state == RewardState.SHOWING:
		_set_state(RewardState.REWARDED)


func _on_closed(pid: String) -> void:
	if pid != _current_pid or not reward_state in [RewardState.SHOWING, RewardState.REWARDED]:
		return
	var earned := reward_state == RewardState.REWARDED
	if not earned:
		_set_state(RewardState.DISMISSED)
		_log("dismissed")
	_finish_fullscreen_ad(false)
	_current_pid = ""
	_set_state(RewardState.IDLE)
	rewarded_result.emit("rewarded" if earned else "dismissed")


func _on_show_failed(pid: String, _message: String) -> void:
	if pid != _current_pid or reward_state != RewardState.SHOWING:
		return
	_last_failure_at = _now()
	_current_pid = ""
	_end_fullscreen()
	_set_state(RewardState.FAILED)
	_log("failed")
	rewarded_result.emit("failed")


# --- interstitials -------------------------------------------------------------

## Call after a level's completion has been saved (Progression already counted
## a first-time dragon completion). Only preloads; never shows anything.
func on_level_completed(_is_tutorial: bool) -> void:
	_preload_interstitial_if_due_soon()


func dragons_since_interstitial() -> int:
	return progression.ad_dragons_since_interstitial() if progression != null else 0


func interstitial_ready() -> bool:
	return _interstitial_ready


## One line of ad state for logs (no identifiers).
func debug_summary() -> String:
	return "reward_state=%s show_when_ready=%s fullscreen=%s rewarded_error='%s' interstitial ready=%s loading=%s error='%s' due_count=%d" % [
		RewardState.keys()[reward_state], _show_when_ready, _fullscreen, last_rewarded_error,
		_interstitial_ready, _interstitial_loading, last_interstitial_error, dragons_since_interstitial()]


## Why an interstitial would not show at this slot now ("" = it would).
func interstitial_blocked_reason(context: String) -> String:
	if not ads_permitted():
		return "ads_not_permitted"
	# A rewarded ad on screen, or one the player asked for and is waiting
	# on, blocks; a quiet background preload does not.
	if _fullscreen or _show_when_ready or reward_state in [RewardState.SHOWING, RewardState.REWARDED]:
		return "busy"
	var r := interstitials.blocked_reason(_now(), context, dragons_since_interstitial())
	if r != "":
		return r
	if not _interstitial_ready:
		return "not_loaded"
	return ""


## Shows an already-loaded interstitial if every rule allows it right now.
## Never waits for a load: returns false and the game continues at once; a
## due ad then stays due for the next slot (the counter is not touched).
func maybe_show_interstitial(context: String) -> bool:
	var reason := interstitial_blocked_reason(context)
	if reason != "":
		if reason == "not_loaded":
			_preload_interstitial_if_due_soon()
		_log_interstitial("skipped_" + reason)
		return false
	_interstitial_ready = false
	_dragons_before_show = dragons_since_interstitial()
	progression.reset_ad_dragon_counter()
	if persist.is_valid():
		persist.call()
	interstitials.on_fullscreen_ad(_now())
	_begin_fullscreen()
	_log_interstitial("shown")
	provider.show_interstitial()
	return true


func _preload_interstitial_if_due_soon() -> void:
	if not ads_permitted() or _interstitial_ready or _interstitial_loading:
		return
	if interstitials.restricted_audience or not limits.interstitials_enabled:
		return
	if not interstitials.almost_due(dragons_since_interstitial()):
		return
	_interstitial_loading = true
	provider.load_interstitial()


func _on_interstitial_loaded() -> void:
	_interstitial_loading = false
	_interstitial_ready = true


func _on_interstitial_load_failed(code: String, message: String) -> void:
	_interstitial_loading = false
	last_interstitial_error = "%s: %s" % [code, message]
	_log_interstitial("load_failed_" + code)


func _on_interstitial_done() -> void:
	interstitials.on_fullscreen_ad(_now())
	_end_fullscreen()


## Not shown after all: the ad is still due (restore the counter).
func _on_interstitial_show_failed(_message: String) -> void:
	if _dragons_before_show > dragons_since_interstitial():
		progression.set_ad_dragons_since_interstitial(_dragons_before_show)
		if persist.is_valid():
			persist.call()
	_dragons_before_show = 0
	_log_interstitial("show_failed")
	_end_fullscreen()


func _log_interstitial(result: String) -> void:
	if events != null:
		events.log_event("ad_result", {"format": "interstitial", "result": result})


# --- helpers --------------------------------------------------------------------

func _now() -> float:
	return clock.call() if clock.is_valid() else Time.get_ticks_msec() / 1000.0


func _finish_fullscreen_ad(_was_interstitial: bool) -> void:
	interstitials.on_fullscreen_ad(_now())
	_end_fullscreen()


func _begin_fullscreen() -> void:
	if not _fullscreen:
		_fullscreen = true
		fullscreen_started.emit()


func _end_fullscreen() -> void:
	if _fullscreen:
		_fullscreen = false
		fullscreen_ended.emit()


func _set_state(s: RewardState) -> void:
	if reward_state != s:
		reward_state = s
		reward_state_changed.emit(s)


func _log(result: String) -> void:
	if events != null:
		events.log_event("ad_result", {"format": "rewarded", "result": result})
