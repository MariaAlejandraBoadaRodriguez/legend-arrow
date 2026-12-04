#!/usr/bin/env bash
# Asserts an APK's identity and native-library requirements.
# Usage: scripts/check_apk.sh path/to.apk   (needs ANDROID_HOME build-tools)
set -euo pipefail
APK="$1"
EXPECTED_PACKAGE="com.mariaalejandraboada.legendarrow"
MIN_SDK_MAX=26        # we promise to run on API 26+
BT="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)"
fail=0
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }
# aapt2 is preferred; old SDKs/distro packages only ship aapt.
AAPT="$BT/aapt2"; [[ -x "$AAPT" ]] || AAPT="$BT/aapt"

badging="$("$AAPT" dump badging "$APK")"
pkg="$(sed -n "s/^package: name='\([^']*\)'.*/\1/p" <<<"$badging")"
vcode="$(sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p" <<<"$badging" | head -1)"
vname="$(sed -n "s/.*versionName='\([^']*\)'.*/\1/p" <<<"$badging" | head -1)"
minsdk="$(sed -n "s/^minSdkVersion:'\([0-9]*\)'/\1/p;s/^sdkVersion:'\([0-9]*\)'/\1/p" <<<"$badging" | head -1)"
target="$(sed -n "s/^targetSdkVersion:'\([0-9]*\)'/\1/p" <<<"$badging" | head -1)"
label="$(sed -n "s/^application-label:'\([^']*\)'/\1/p" <<<"$badging" | head -1)"
echo "package=$pkg versionCode=$vcode versionName=$vname minSdk=$minsdk targetSdk=$target label=$label"
grep "uses-permission" <<<"$badging" || true

check "package id is $EXPECTED_PACKAGE" '[[ "$pkg" == "$EXPECTED_PACKAGE" ]]'
check "app label is Legend Arrow" '[[ "$label" == "Legend Arrow" ]]'
check "minSdk <= $MIN_SDK_MAX" '[[ -n "$minsdk" && "$minsdk" -le $MIN_SDK_MAX ]]'
check "versionCode >= 1" '[[ -n "$vcode" && "$vcode" -ge 1 ]]'
check "no location/camera/microphone/contacts permissions" '! grep -qE "LOCATION|CAMERA|RECORD_AUDIO|CONTACTS" <<<"$badging"'
# Advertising ID (0.3.0, D-59): present exactly when the ads SDK is in the
# build (13+ audience); never in a no-ads build. Privacy Sandbox: never.
if [[ "${EXPECT_AD_ID:-${EXPECT_ADS_PLUGIN:-1}}" == "1" ]]; then
  check "advertising-ID permission declared (ads build, 13+ audience)" 'grep -q "com.google.android.gms.permission.AD_ID" <<<"$badging"'
else
  check "no advertising-ID permission (no-ads build)" '! grep -q "permission.AD_ID" <<<"$badging"'
fi
check "no Privacy Sandbox ad permissions" '! grep -q "ACCESS_ADSERVICES" <<<"$badging"'
check "no notification permission" '! grep -q "POST_NOTIFICATIONS" <<<"$badging"'
# Device features (0.2.1, D-53): Google Play hides the app from devices that
# lack a required feature, including features it infers ("implied"). Only the
# features in tools/required_features_allowlist.txt may be required.
required="$(grep -oE "uses-(implied-)?feature: name='[^']+'" <<<"$badging" | sed -E "s/.*name='([^']+)'.*/\1/" | sort -u)"
not_required="$(grep -oE "uses-feature-not-required: name='[^']+'" <<<"$badging" | sed -E "s/.*name='([^']+)'.*/\1/" | sort -u)"
echo "required features: $(tr '\n' ' ' <<<"$required")"
echo "not-required features: $(tr '\n' ' ' <<<"$not_required")"
allowed_req="$(grep -vE '^(#|$)' "$(dirname "$0")/../tools/required_features_allowlist.txt" | sort -u)"
unexpected="$(comm -23 <(echo "$required") <(echo "$allowed_req") | grep . || true)"
[[ -z "$unexpected" ]] || echo "  required but not in tools/required_features_allowlist.txt: $unexpected"
check "no uses-feature required unintentionally" '[[ -z "$unexpected" ]]'
check "android.hardware.screen.portrait declared not required" 'grep -qx "android.hardware.screen.portrait" <<<"$not_required"'
if [[ "${EXPECT_ADS_PLUGIN:-1}" == "1" ]]; then
  if [[ "$(basename "$AAPT")" == "aapt2" ]]; then
    manifest="$("$AAPT" dump xmltree --file AndroidManifest.xml "$APK" 2>/dev/null || true)"
  else
    manifest="$("$AAPT" dump xmltree "$APK" AndroidManifest.xml 2>/dev/null || true)"
  fi
  check "manifest could be dumped" '[[ -n "$manifest" ]]'
  check "INTERNET permission declared (ads only)" 'grep -q "android.permission.INTERNET" <<<"$badging"'
  check "LegendAds plugin registered in manifest" 'grep -q "org.godotengine.plugin.v2.LegendAds" <<<"$manifest"'
  check "LegendAdsPlugin class packaged" 'unzip -p "$APK" "classes*.dex" | grep -aq "LegendAdsPlugin"'
  check "debug build uses Google test app id" 'grep -q "ca-app-pub-3940256099942544~3347511713" <<<"$manifest"'
fi

libs="$(unzip -l "$APK" | awk '{print $4}' | grep '^lib/' || true)"
echo "$libs"
check "arm64-v8a engine library present" 'grep -q "^lib/arm64-v8a/.*\.so$" <<<"$libs"'
check "x86_64 library present (emulator)" 'grep -q "^lib/x86_64/.*\.so$" <<<"$libs"'
check "no 32-bit-only ABI without 64-bit" '! grep -q "^lib/armeabi-v7a/" <<<"$libs" || grep -q "^lib/arm64-v8a/" <<<"$libs"'
check "16 KB page size: ELF segments and zip offsets" 'python3 "$(dirname "$0")/check_page_size.py" "$APK"'
check "APK signature verifies" '"$BT/apksigner" verify "$APK" >/dev/null 2>&1'
echo "targetSdk note: spec asks for >= 36; template value is $target (see DECISIONS D-20)."
exit $fail
