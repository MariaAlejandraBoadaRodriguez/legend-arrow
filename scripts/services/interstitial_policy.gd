class_name InterstitialPolicy
extends RefCounted
## When an interstitial may appear (0.3.0, D-63, supersedes D-61):
## - cadence: after every N first-time dragon completions (N = 4; replays,
##   restarts and the tutorial never count). The counter lives in the save
##   (Progression) so quitting does not reset it; it resets when an
##   interstitial is shown;
## - only at a natural transition after a completion: Continue on the dragon's
##   page after its fresh awakening, or Results -> Next. Never during a puzzle,
##   the tutorial or an awakening, on launch/resume or on the Back key (those
##   contexts are simply not slots);
## - at least 180 s since ANY full-screen ad (rewarded included) and at least
##   120 s since app launch; only if already loaded (checked by AdService);
## - no per-session cap. A blocked slot leaves the ad due for the next slot.
## Never for child/unknown audiences (not used by the shipped 13+ config).

const CONTEXT_AFTER_DRAGON := "after_dragon"     # Continue on the dragon page after a fresh awakening
const CONTEXT_RESULTS_NEXT := "results_next"     # Results -> Next, no awakening pending
const SLOTS := [CONTEXT_AFTER_DRAGON, CONTEXT_RESULTS_NEXT]

var limits: RemoteConfig
var restricted_audience := true
var launched_at := 0.0           # seconds, from the injected clock
var last_fullscreen_at := -INF   # start or end of the latest full-screen ad


func _init(p_limits: RemoteConfig, p_restricted: bool) -> void:
	limits = p_limits
	restricted_audience = p_restricted


func on_fullscreen_ad(now: float) -> void:
	last_fullscreen_at = maxf(last_fullscreen_at, now)


func is_due(dragons_since_last: int) -> bool:
	return dragons_since_last >= limits.dragons_between_interstitials


## One completion away from due (or due): time to preload.
func almost_due(dragons_since_last: int) -> bool:
	return dragons_since_last >= limits.dragons_between_interstitials - 1


## Returns "" when allowed, otherwise the reason it is not.
func blocked_reason(now: float, context: String, dragons_since_last: int) -> String:
	if restricted_audience:
		return "restricted_audience"
	if not limits.interstitials_enabled:
		return "disabled"
	if not SLOTS.has(context):
		return "context"
	if not is_due(dragons_since_last):
		return "not_due"
	if now - launched_at < RemoteConfig.SECONDS_AFTER_LAUNCH:
		return "launch"
	if now - last_fullscreen_at < limits.min_seconds_between_fullscreen:
		return "cooldown"
	return ""


func allowed(now: float, context: String, dragons_since_last: int) -> bool:
	return blocked_reason(now, context, dragons_since_last) == ""
