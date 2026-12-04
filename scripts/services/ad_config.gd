class_name AdConfig
extends RefCounted
## Ad identifiers and audience declaration. Development and CI always use
## Google's official test IDs. Real IDs are owner-supplied at release time in
## res://ads_release.json (not committed; see docs/ADS_AND_PRIVACY.md).

## Google's published sample IDs live in res://config/ads_test_ids.json
## (safe to commit; they never serve live ads). The release AAB preset
## excludes that file, so a store build carries no test ID at all (D-65).
const TEST_IDS_FILE := "res://config/ads_test_ids.json"
## Google's sample publisher, to refuse test IDs in a release config.
const TEST_PUBLISHER := "ca-app-pub-3940256099942544"
const RELEASE_FILE := "res://ads_release.json"

## 0.3.0 (D-58): Google Play target audience is 13+ only, so the game's
## audience is "adult" (= not child-directed, not under the age of consent).
## "child"/"unknown" are kept for the restrictive treatment (native code
## enforces it), never used by the shipped config.
const AUDIENCES := ["child", "unknown", "adult"]
const SHIPPED_AUDIENCE := "adult"
## D-64: maximum ad content rating for the 13+ audience.
const MAX_RATING := "T"
const DEBUG_GEOGRAPHIES := ["EEA", "OTHER", "US_STATE"]

var app_id := ""
var rewarded_unit := ""
var interstitial_unit := ""
var audience := SHIPPED_AUDIENCE
var consent_configured := true   # UMP message set up in the AdMob console
var is_test := true
## Test configs only (emulator E2E): UMP debug geography and a clean consent
## state. Ignored by the native side unless `test` is true.
var debug_geography := ""
var reset_consent := false


## {app_id, rewarded_unit, interstitial_unit} from the test file; {} when the
## file is not packaged (release AAB).
static func test_ids() -> Dictionary:
	if not FileAccess.file_exists(TEST_IDS_FILE):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(TEST_IDS_FILE))
	return d if typeof(d) == TYPE_DICTIONARY else {}


static func test_config() -> AdConfig:
	var c := AdConfig.new()
	var ids := test_ids()
	c.app_id = str(ids.get("app_id", ""))
	c.rewarded_unit = str(ids.get("rewarded_unit", ""))
	c.interstitial_unit = str(ids.get("interstitial_unit", ""))
	return c


## Release builds read the owner's file; anything else uses test IDs.
static func load_for_build(debug_build: bool) -> AdConfig:
	if debug_build or not FileAccess.file_exists(RELEASE_FILE):
		return test_config()
	var d = JSON.parse_string(FileAccess.get_file_as_string(RELEASE_FILE))
	return from_dict(d if typeof(d) == TYPE_DICTIONARY else {})


static func from_dict(d: Dictionary) -> AdConfig:
	var c := AdConfig.new()
	c.app_id = str(d.get("app_id", ""))
	c.rewarded_unit = str(d.get("rewarded_unit", ""))
	c.interstitial_unit = str(d.get("interstitial_unit", ""))
	c.audience = str(d.get("audience", "unknown"))  # missing = restrictive
	c.consent_configured = bool(d.get("consent_configured", false))
	c.is_test = false
	return c


## Problems that must block ad requests in a release build. Empty = OK.
func release_errors() -> Array[String]:
	var errors: Array[String] = []
	for pair in [["app_id", app_id], ["rewarded_unit", rewarded_unit], ["interstitial_unit", interstitial_unit]]:
		var v: String = pair[1]
		if v.is_empty():
			errors.append("%s is missing" % pair[0])
		elif v.begins_with(TEST_PUBLISHER):
			errors.append("%s is a Google test ID" % pair[0])
		elif not v.begins_with("ca-app-pub-"):
			errors.append("%s is not an AdMob ID" % pair[0])
	if not app_id.contains("~"):
		errors.append("app_id must be an app ID (contains '~')")
	if audience != SHIPPED_AUDIENCE:
		errors.append("audience must be '%s' (13+ only, D-58)" % SHIPPED_AUDIENCE)
	if not consent_configured:
		errors.append("consent (UMP) message is not configured")
	return errors


## Child/unknown would get child-directed, under-age, G-rated requests and no
## interstitials. The shipped 13+ config is never restricted (D-58).
func restricted() -> bool:
	return audience != "adult"


func to_provider_dict() -> Dictionary:
	var d := {
		"app_id": app_id,
		"rewarded_unit": rewarded_unit,
		"interstitial_unit": interstitial_unit,
		"audience": audience,
		"child_directed": restricted(),
		"under_age_of_consent": restricted(),
		"max_ad_content_rating": "G" if restricted() else MAX_RATING,
		"test": is_test,
	}
	if is_test:
		if DEBUG_GEOGRAPHIES.has(debug_geography):
			d["debug_geography"] = debug_geography
		if reset_consent:
			d["reset_consent"] = true
	return d
