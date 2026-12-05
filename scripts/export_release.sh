#!/usr/bin/env bash
# Exports the release Android App Bundle and validates it with bundletool.
#
#   Real release (owner): ads_release.json present + upload key in env:
#     GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD
#     scripts/export_release.sh
#   Signed release without ads (no AdMob account yet): upload key in env,
#   ads plugin and Google SDKs left out of the build, no ads_release.json:
#     scripts/export_release.sh --no-ads
#   CI rehearsal (never uploaded): throwaway key; with ads it uses the same
#   ads_release.json as a release, written from the owner's repository
#   variables by scripts/write_ads_config.sh (D-65):
#     scripts/export_release.sh --rehearsal [--no-ads]
#
# EXPECT_VERSION_CODE (optional) makes the run fail unless the bundle carries
# exactly that versionCode.
#
# Output: build/android/legend-arrow-release.aab (+ .sha256, aab_report.txt,
# universal APK built from the bundle for the same checks as the debug APK).
# Needs ANDROID_HOME, JAVA_HOME, the LegendAds AAR (scripts/build_ads_plugin.sh)
# and network for templates/bundletool on first run.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
REHEARSAL=0
NO_ADS=0
for arg in "$@"; do
  case "$arg" in
    --rehearsal) REHEARSAL=1 ;;
    --no-ads) NO_ADS=1 ;;
    *) echo "usage: export_release.sh [--rehearsal] [--no-ads]" >&2; exit 2 ;;
  esac
done
if (( NO_ADS )); then export LEGEND_ADS_DISABLED=1; fi
GODOT="${GODOT:-$("$ROOT/scripts/install_godot.sh")}"
OUT_DIR="$ROOT/build/android"
AAB="$OUT_DIR/legend-arrow-release.aab"
BUNDLETOOL_VERSION="1.18.1"
BUNDLETOOL_SHA256="675786493983787ffa11550bdb7c0715679a44e1643f3ff980a529e9c822595c"
: "${ANDROID_HOME:?ANDROID_HOME must point to an Android SDK}"
: "${JAVA_HOME:?JAVA_HOME must point to JDK 17}"
mkdir -p "$OUT_DIR"

# Templates + editor settings + debug keystore are shared with the debug export.
SKIP_DEBUG_EXPORT=1 "$ROOT/scripts/export_android.sh" >/dev/null

if (( NO_ADS )); then
  [[ ! -f "$ROOT/ads_release.json" ]] || { echo "!! --no-ads build must not have ads_release.json" >&2; exit 1; }
else
  [[ -f "$ROOT/ads_release.json" ]] || { echo "!! ads_release.json missing: run scripts/write_ads_config.sh (ADMOB_* variables); use --no-ads for a build without ads" >&2; exit 1; }
fi
if (( REHEARSAL )); then
  KEY="$ROOT/build/rehearsal-upload.keystore"   # throwaway, regenerated per run
  rm -f "$KEY"
  PASS="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KEY" -alias rehearsal -storepass "$PASS" -keypass "$PASS" \
    -dname "CN=Legend Arrow CI rehearsal (not for Play)" -keyalg RSA -keysize 2048 -validity 30 >/dev/null 2>&1
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEY"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="rehearsal"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$PASS"
else
  : "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?set the upload keystore (see docs/RELEASE.md)}"
  : "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:?}"
  : "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:?}"
  [[ -f "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ]] || { echo "!! keystore file not found" >&2; exit 1; }
fi

rm -f "$AAB"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
"$GODOT" --headless --path "$ROOT" --install-android-build-template --export-release "Android AAB" "$AAB" 2>&1 | tee "$OUT_DIR/export_release.log"
[[ -s "$AAB" ]] || { echo "!! export produced no AAB" >&2; exit 1; }
if grep -E "^ERROR|SCRIPT ERROR|USER ERROR" "$OUT_DIR/export_release.log"; then
  echo "!! release export logged errors" >&2; exit 1
fi

# bundletool (pinned + checksum-verified).
BT_JAR="${BUNDLETOOL_JAR:-$ROOT/build/bundletool-$BUNDLETOOL_VERSION.jar}"
if [[ ! -f "$BT_JAR" ]]; then
  curl -sSLf --retry 4 --retry-delay 2 -o "$BT_JAR" \
    "https://github.com/google/bundletool/releases/download/$BUNDLETOOL_VERSION/bundletool-all-$BUNDLETOOL_VERSION.jar"
fi
echo "$BUNDLETOOL_SHA256  $BT_JAR" | sha256sum -c - >/dev/null || { echo "!! bundletool checksum mismatch" >&2; exit 1; }
bt() { "$JAVA_HOME/bin/java" -jar "$BT_JAR" "$@"; }

REPORT="$OUT_DIR/aab_report.txt"
fail=0
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }
{
  mode="$([[ $REHEARSAL == 1 ]] && echo 'REHEARSAL (throwaway key, NOT for upload)' || echo 'RELEASE (upload key)')"
  echo "mode: $mode; ads: $([[ $NO_ADS == 1 ]] && echo 'not included (--no-ads)' || echo 'included')"
  check "bundletool validate" 'bt validate --bundle="$AAB" >/dev/null'
  manifest="$(bt dump manifest --bundle="$AAB")"
  pkg="$(grep -o 'package="[^"]*"' <<<"$manifest" | head -1 | cut -d'"' -f2)"
  vcode="$(grep -o 'android:versionCode="[^"]*"' <<<"$manifest" | head -1 | cut -d'"' -f2)"
  vname="$(grep -o 'android:versionName="[^"]*"' <<<"$manifest" | head -1 | cut -d'"' -f2)"
  target="$(grep -o 'android:targetSdkVersion="[^"]*"' <<<"$manifest" | head -1 | cut -d'"' -f2)"
  echo "package=$pkg versionCode=$vcode versionName=$vname targetSdk=$target"
  check "package id" '[[ "$pkg" == "com.mariaalejandraboada.legendarrow" ]]'
  if [[ -n "${EXPECT_VERSION_CODE:-}" ]]; then
    check "versionCode is $EXPECT_VERSION_CODE" '[[ "$vcode" == "$EXPECT_VERSION_CODE" ]]'
  fi
  if (( NO_ADS )); then
    check "no AdMob app id in manifest (ads not included)" '! grep -q "com.google.android.gms.ads.APPLICATION_ID" <<<"$manifest"'
    check "no Google Mobile Ads / LegendAds code packaged" '! unzip -p "$AAB" "base/dex/*.dex" 2>/dev/null | grep -aqE "com/google/android/gms/ads/MobileAds|LegendAdsPlugin"'
  else
    # 0.3.0 with-ads (D-65): the owner's IDs in, Google's test IDs out.
    rel_app="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["app_id"])' "$ROOT/ads_release.json")"
    rel_units="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["rewarded_unit"]); print(d["interstitial_unit"])' "$ROOT/ads_release.json")"
    man_app="$(grep -oE 'com.google.android.gms.ads.APPLICATION_ID"[^>]*android:value="[^"]+"' <<<"$manifest" | sed -E 's/.*android:value="([^"]+)"/\1/' | head -1)"
    check "manifest AdMob app id is the owner's (publisher pub-1886828914694492, from ads_release.json)" \
      '[[ -n "$man_app" && "$man_app" == "$rel_app" && "$man_app" == ca-app-pub-1886828914694492~* ]]'
    entries="$(unzip -Z1 "$AAB")"
    echo "ads config entries: $(grep -E 'ads_release|ads_test_ids' <<<"$entries" | tr '\n' ' ')"
    # Godot packs game files in the install-time asset pack (run 47283231582).
    check "ads_release.json packaged (install-time asset pack)" 'grep -qx "assetPackInstallTime/assets/ads_release.json" <<<"$entries"'
    check "test-ID file NOT packaged (config/ads_test_ids.json)" '! grep -q "ads_test_ids.json" <<<"$entries"'
    # Every entry, uncompressed (tools/scan_ad_ids.py): a positive control
    # first (both real unit IDs found = the scan reads asset contents), then
    # no Google test ID anywhere. Owner IDs are redacted in the log.
    scan="$(python3 "$ROOT/tools/scan_ad_ids.py" "$AAB" --owner-publisher ca-app-pub-1886828914694492)"
    echo "AdMob IDs in the bundle (entry, id; owner's redacted):"; sed 's/^/  /' <<<"$scan"
    found_units="$(python3 - "$AAB" "$ROOT/ads_release.json" <<'PY'
import json, sys, zipfile
d = json.load(open(sys.argv[2])); want = {d["rewarded_unit"].encode(), d["interstitial_unit"].encode()}
z = zipfile.ZipFile(sys.argv[1]); seen = set()
for i in z.infolist():
    b = z.read(i)
    seen |= {w for w in want if w in b}
print(len(seen))
PY
)"
    check "scan finds the owner's 2 ad unit IDs in the bundle (scan works)" '[[ "$found_units" == 2 ]]'
    check "NO Google test app/unit ID anywhere in the bundle" '! grep -qE "ca-app-pub-3940256099942544[~/]" <<<"$scan"'
    # The only other ID allowed: Google's all-zero placeholder, only in dex
    # code, and only if the Google Mobile Ads / UMP library in this build's
    # Gradle cache provably contains it (run 47283231582 found it in
    # classes.dex). Anything else, anywhere, fails.
    PLACEHOLDER="ca-app-pub-0000000000000000~0000000000"
    others="$(grep -v $'\tOWNER:' <<<"$scan" | grep . || true)"
    unexplained="$(grep -vE "^base/dex/classes[0-9]*\.dex"$'\t'"$PLACEHOLDER\$" <<<"$others" | grep . || true)"
    if grep -q "$PLACEHOLDER" <<<"$others"; then
      src="$(python3 "$ROOT/tools/find_in_gradle_aars.py" "$PLACEHOLDER" || true)"
      echo "all-zero placeholder app id found in: ${src:-NO Google library in the Gradle cache}"
      [[ -n "$src" ]] || unexplained+=$'\n'"placeholder not traced to a Google library"
    fi
    [[ -z "$unexplained" ]] || { echo "unexplained AdMob IDs:"; sed 's/^/  /' <<<"$unexplained"; }
    check "no other publisher's app/unit ID in the bundle (Google SDK's all-zero placeholder traced and allowed)" '[[ -z "$unexplained" ]]'
  fi
  check "targetSdk >= 35 (Play requirement)" '[[ -n "$target" && "$target" -ge 35 ]]'
  check "release build is not debuggable" '! grep -q "android:debuggable=\"true\"" <<<"$manifest"'
  check "no Privacy Sandbox ad permissions" '! grep -q "ACCESS_ADSERVICES" <<<"$manifest"'
  if (( NO_ADS )); then
    check "no advertising-ID permission (no-ads build)" '! grep -q "permission.AD_ID" <<<"$manifest"'
  else
    check "advertising-ID permission declared (with-ads, 13+, D-59)" 'grep -q "com.google.android.gms.permission.AD_ID" <<<"$manifest"'
  fi
  # Merged-manifest permission audit (v0.3): EXACT match against the list for
  # this build mode. Anything extra or missing fails.
  perm_list="$ROOT/tools/permissions_$([[ $NO_ADS == 1 ]] && echo no_ads || echo with_ads).txt"
  perms="$(grep -oE '<uses-permission[^>]*android:name="[^"]+"' <<<"$manifest" | sed -E 's/.*android:name="([^"]+)".*/\1/' | sort -u)"
  echo "permissions:"; sed 's/^/  /' <<<"$perms"
  expected="$(grep -vE '^(#|$)' "$perm_list" | sed "s/{pkg}/$pkg/" | sort -u)"
  extra="$(comm -23 <(echo "$perms") <(echo "$expected") | grep . || true)"
  missing="$(comm -13 <(echo "$perms") <(echo "$expected") | grep . || true)"
  [[ -z "$extra" ]] || echo "  not in $(basename "$perm_list"): $extra"
  [[ -z "$missing" ]] || echo "  in $(basename "$perm_list") but not in the manifest: $missing"
  check "permissions exactly match $(basename "$perm_list")" '[[ -z "$extra" && -z "$missing" ]]'
  files="$(unzip -l "$AAB" | awk '{print $4}')"
  check "arm64-v8a native libs" 'grep -q "^base/lib/arm64-v8a/.*\.so$" <<<"$files"'
  check "armeabi-v7a native libs (32-bit phones)" 'grep -q "^base/lib/armeabi-v7a/.*\.so$" <<<"$files"'
  # Game files live in the install-time asset pack, not base/assets (run
  # 47283231582); check both, and that the pack exists so this can't pass empty.
  check "game files in the install-time asset pack (>= 100 files)" '(( $(grep -c "^assetPackInstallTime/assets/." <<<"$files") >= 100 ))'
  check "no tests/tools/docs packaged" '! grep -qE "^(base|assetPackInstallTime)/assets/(tests|tools|docs|addons/gut)/" <<<"$files"'
  # Universal APK from the bundle -> same identity / 16 KB / signature checks.
  rm -rf "$OUT_DIR/universal"
  mkdir -p "$OUT_DIR/universal"
  bt build-apks --bundle="$AAB" --output="$OUT_DIR/universal/u.apks" --mode=universal \
    --ks="$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" --ks-key-alias="$GODOT_ANDROID_KEYSTORE_RELEASE_USER" \
    --ks-pass="pass:$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD" >/dev/null
  unzip -q -o "$OUT_DIR/universal/u.apks" universal.apk -d "$OUT_DIR/universal"
  check "universal APK from bundle passes check_apk (release)" \
    'EXPECT_ADS_PLUGIN=0 EXPECT_AD_ID=$((1 - NO_ADS)) "$ROOT/scripts/check_apk.sh" "$OUT_DIR/universal/universal.apk" > "$OUT_DIR/universal/apk_report.txt"'
  # Download size per device configuration (spec §14: <= 120 MB per delivery).
  bt build-apks --bundle="$AAB" --output="$OUT_DIR/universal/split.apks" \
    --ks="$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" --ks-key-alias="$GODOT_ANDROID_KEYSTORE_RELEASE_USER" \
    --ks-pass="pass:$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD" >/dev/null
  sizes="$(bt get-size total --apks="$OUT_DIR/universal/split.apks" --dimensions=ABI | tr -d '\r')"  # CRLF output
  echo "download size by ABI (bytes, MIN,MAX):"; echo "$sizes"
  max_arm64="$(awk -F, '/arm64-v8a/ {print $3}' <<<"$sizes")"
  check "arm64 phone download <= 120 MB (spec §14)" '[[ "$max_arm64" =~ ^[0-9]+$ ]] && (( max_arm64 <= 125829120 ))'
  # Public certificate fingerprint of the signing key: compare it with the
  # upload key certificate shown in Play Console (App integrity).
  # (Before: `keytool -printcert -jarfile` via $JAVA_HOME printed nothing on CI,
  # run 44462316343; read the certificate from the signing keystore instead.)
  KEYTOOL="$( [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/keytool" ]] && echo "$JAVA_HOME/bin/keytool" || command -v keytool || true)"
  cert="$("$KEYTOOL" -list -v -keystore "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" -alias "$GODOT_ANDROID_KEYSTORE_RELEASE_USER" \
          -storepass "$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD" 2>/dev/null | grep -E "Owner:|SHA256:" || true)"
  echo "signing certificate:"; sed 's/^/  /' <<<"$cert"
  check "signing certificate SHA-256 printed" 'grep -qE "SHA256: ([0-9A-F]{2}:){31}[0-9A-F]{2}" <<<"$cert"'
  echo "REPORT COMPLETE"
} | tee "$REPORT"
# The block runs in a pipeline subshell: trust only a complete report.
grep -q "^REPORT COMPLETE" "$REPORT" || { echo "!! AAB checks aborted early" >&2; fail=1; }
if grep -q "^FAIL" "$REPORT"; then fail=1; fi
(cd "$OUT_DIR" && sha256sum "$(basename "$AAB")" > "$(basename "$AAB").sha256")
cat "$OUT_DIR/$(basename "$AAB").sha256"
rm -f "$ROOT/build/rehearsal-upload.keystore"
exit $fail
