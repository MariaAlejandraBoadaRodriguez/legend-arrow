#!/usr/bin/env bash
# Android end-to-end suite on a running emulator/device (adb). Installs the
# debug APK on a clean data dir and runs the DeviceE2E journeys inside the real
# app, one launch per journey; "_a" -> "_b" pairs are separated by
# `am force-stop` (process killed, no graceful quit). Ads are the in-app mock,
# except the "ads_real_*" journeys (0.3.0): the real Google SDKs with Google's
# TEST IDs only (debug build), consent region forced by UMP debug settings.
#
#   scripts/android_e2e.sh build/android/legend-arrow-debug.apk [out_dir]
#
# Evidence in out_dir: per-journey logcat, in-app result files and PNGs, a
# system screencap per journey and junit.xml. Exits non-zero on any failure.
set -euo pipefail
APK="${1:?usage: android_e2e.sh <apk> [out_dir]}"
OUT="${2:-build/e2e-android}"
PKG="com.mariaalejandraboada.legendarrow"
JOURNEYS=(${E2E_JOURNEYS:-fresh_install partial_a partial_b blocked_undo hint_ad awakening_replay settings_a settings_b replay_times background_resume rotate world_unlock memory_transitions})
TIMEOUT_S="${E2E_TIMEOUT_S:-300}"
rm -rf "$OUT"
mkdir -p "$OUT/app" "$OUT/screencap" "$OUT/logcat" "$OUT/ui_dumps"

adb wait-for-device
adb shell getprop ro.build.version.release | sed 's/^/android: /'
# Profile override (v0.2 §8/§9.3): exact screen size and density.
if [[ -n "${E2E_WM_SIZE:-}" ]]; then adb shell wm size "$E2E_WM_SIZE"; fi
if [[ -n "${E2E_WM_DENSITY:-}" ]]; then adb shell wm density "$E2E_WM_DENSITY"; fi
adb shell wm size | sed 's/^/display: /'
adb shell wm density | sed 's/^/density: /'
adb install -r -g "$APK" >/dev/null
# Let the install's package broadcasts finish before the first launch: on
# API 34 "package added" arrived 23 s after `adb install` returned and killed
# the running game in fresh_install (run 47392667764). Best effort on images
# without these commands (API 26); the result is logged.
timeout 120 adb shell am wait-for-broadcast-idle >/dev/null 2>&1 && echo "package broadcasts: idle" || echo "package broadcasts: wait not supported or timed out"
# Larger log buffer so a journey's lines are less likely to be evicted
# (best effort: not every image accepts it; the action loop does not rely on it).
adb logcat -G 16M >/dev/null 2>&1 && echo "logcat buffer: 16M" || echo "logcat buffer: default (resize refused)"
ACTIVITY="$(adb shell cmd package resolve-activity --brief "$PKG" | tr -d '\r' | tail -1)"
echo "launch activity: $ACTIVITY"
[[ "$ACTIVITY" == "$PKG/"* ]] || { echo "android_e2e: launcher activity not found" >&2; exit 1; }

# A single `pidof` miss is not death: adb on CI emulators drops calls
# ("device offline", "protocol fault"). Require 3 consecutive misses over a
# working adb link before killing the journey (CI run 40561130695 force-stopped
# a healthy, slowly starting app on one miss).
app_dead() {
  local misses=0
  for _ in 1 2 3; do
    adb shell echo ok 2>/dev/null | grep -q ok || return 1   # adb itself unhealthy: unknown, not dead
    if adb shell pidof "$PKG" >/dev/null 2>&1; then return 1; fi
    misses=$((misses + 1))
    sleep 2
  done
  (( misses == 3 ))
}

# Fresh app data before a journey. Not `pm clear`: on CI emulators it took
# effect up to ~25 s after the command returned (run 44934453130, API 34: the
# clear killed the app and wiped its data 18 s into the first journey; the
# 0.2.0 API 26 "save missing right after install + pm clear" had the same
# shape). Instead: stop the app, wait until its process is gone, delete the
# app's own data with run-as, and check it is empty. Every step is
# synchronous, so nothing lands later in the middle of a journey.
clear_data() {
  adb shell am force-stop "$PKG"
  for _ in $(seq 1 20); do
    adb shell pidof "$PKG" >/dev/null 2>&1 || break
    sleep 1
  done
  if adb shell pidof "$PKG" >/dev/null 2>&1; then
    echo "android_e2e: $PKG still running after force-stop" >&2; exit 1
  fi
  retry adb shell "run-as $PKG sh -c 'rm -rf files cache code_cache no_backup shared_prefs databases app_* && mkdir files'"
  local left
  left="$(adb shell "run-as $PKG sh -c 'ls -A files shared_prefs databases 2>/dev/null'" | tr -d '\r' || true)"
  [[ -z "$left" ]] || { echo "android_e2e: app data not empty after reset: $left" >&2; exit 1; }
}

# --- 0.3.0: Google's own UI (consent forms, test ads) -------------------------
# Consent forms and full-screen ads are native/WebView UI outside the Godot
# surface, so the script answers them from a `uiautomator dump` (the app only
# sees the result). Patterns are full-match, case-insensitive (tools/ui_find.py).
UI_XML="$OUT/ui_dump.xml"
CONSENT_ACCEPT=('Consent' 'Accept( all)?' 'Agree( to all)?' 'I agree')
CONSENT_DECLINE=('Do not consent' "Don.t consent" 'Reject( all)?' 'Decline( all)?')
CONSENT_MANAGE=('Manage options' 'More options' 'Manage')
CONSENT_CONFIRM=('Confirm choices' 'Save( (&|and) exit)?' 'Confirm' 'Submit')
US_FORM=('.*(sell|share).*(personal|information).*' '.*opt.?out.*' '.*your privacy choices.*' '.*privacy choices.*')
US_CLOSE=('(Confirm|Save|Close|Done|OK|Got it|Submit)( .*)?' 'Back' 'close.*' 'Navigate up' 'Dismiss')
AD_CLOSE=('close' 'close ad' 'skip' 'skip ad' 'skip video' 'close_button' '.*close.*' 'x')
AD_RESUME=('resume( video)?' 'continue( watching)?')
ui_dump() {
  # Bounded: an unbounded dump/cat left a host action hanging with no
  # result and no log (run 47321879608, API 26, consent_accept).
  timeout 45 adb shell uiautomator dump /data/local/tmp/ui.xml >/dev/null 2>&1 || { echo "ui_dump: uiautomator dump failed or timed out ($(date +%T))" >&2; return 1; }
  timeout 20 adb exec-out cat /data/local/tmp/ui.xml > "$UI_XML" 2>/dev/null || { echo "ui_dump: reading the dump failed or timed out ($(date +%T))" >&2; return 1; }
  cp "$UI_XML" "$OUT/ui_dumps/$(date +%s)-${CUR_JOURNEY:-x}.xml" 2>/dev/null || true
}
ui_find() { python3 "$(dirname "$0")/../tools/ui_find.py" "$UI_XML" "$@"; }
ui_tap() {   # ui_tap PATTERN... -> taps the first match, prints its label
  local hit; hit="$(ui_find "$@")" || return 1
  adb shell input tap ${hit%% *} $(cut -d' ' -f2 <<<"$hit")
  cut -d' ' -f3- <<<"$hit"
}
focused() { adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" | tr -d '\r'; }
app_in_front() { focused | grep "mCurrentFocus" | grep -q "$ACTIVITY\|${ACTIVITY#*/}" && ! focused | grep "mCurrentFocus" | grep -q "AdActivity"; }

# After a tap on Google's form (a WebView): confirm the button is gone. A tap
# that lands before the WebView is interactive does nothing (run 47291412765,
# API 26); tap again, at most 2 more times, and say so in the result.
# Prints "" when gone, "+retap(N)" when a re-tap was needed, ">still_open" if not.
form_gone() {
  local -n pats="$1"; local n out=""
  for n in 1 2 3; do
    sleep 4
    if ui_dump && ui_find --has "${pats[@]}"; then
      echo "consent form still open after tap $n (screen $(adb shell wm size | tr -d '\r' | tail -1)): $(ui_find --list)" >&2
      if (( n < 3 )); then
        # The button may sit below the visible part of the WebView (run
        # 47295881394, API 26: three taps on its reported bounds did nothing):
        # scroll the form to its end, read it again, tap.
        nudge
        sleep 2
        ui_dump && ui_tap "${pats[@]}" >/dev/null && out="+scroll_retap($n)"
      fi
    else
      echo "$out"; return
    fi
  done
  echo "$out>still_open"
}

# Small upward swipe: makes the form's WebView refresh its accessibility
# bounds (they were degenerate until a scroll, run 47300756262, API 26).
nudge() {
  local wh; wh="$(adb shell wm size | tr -d '\r' | grep -oE '[0-9]+x[0-9]+' | tail -1)"
  local w="${wh%x*}" h="${wh#*x}"
  adb shell input swipe $((w / 2)) $((h * 3 / 4)) $((w / 2)) $((h / 2)) 300
}

# Keyboard fallback: Google's privacy-options form on API 26/34 exposes its
# button labels but only degenerate bounds, even after scrolling (CI run
# 47305566955). Tab until the focused node is the wanted button, then Enter.
# key_press PATTERN... -> prints the label pressed | returns 1
key_press() {
  local n f
  for n in $(seq 1 10); do
    adb shell input keyevent KEYCODE_TAB
    sleep 0.5
    ui_dump || continue
    f="$(ui_find --focused)" || continue
    local p
    for p in "$@"; do
      if python3 -c 'import re,sys; sys.exit(0 if re.fullmatch(sys.argv[1], sys.argv[2], re.I) else 1)' "$p" "$f"; then
        adb shell input keyevent KEYCODE_ENTER
        echo "key($(tr -cd 'A-Za-z0-9 ' <<<"$f"),tab$n)"
        return 0
      fi
    done
  done
  return 1
}

consent_answer() {   # consent_answer accept|decline -> "tapped:<label>" | "notfound"
  local end=$(( $(date +%s) + 120 )) lbl tries=0 pats name
  if [[ "$1" == accept ]]; then pats=("${CONSENT_ACCEPT[@]}"); name=CONSENT_ACCEPT; else pats=("${CONSENT_DECLINE[@]}"); name=CONSENT_DECLINE; fi
  while (( $(date +%s) < end )); do
    tries=$((tries + 1))
    (( tries % 3 == 0 )) && { nudge; sleep 1; }
    if ui_dump; then
      # 1. The button has usable bounds: tap it, confirm the form closed.
      lbl="$(ui_tap "${pats[@]}")" && { echo "tapped:$lbl$(form_gone "$name")"; return; }
      # 2. The button is there but cannot be located (degenerate bounds on
      #    the privacy-options form, runs 47300756262/47305566955): keyboard.
      if ui_find --has "${pats[@]}"; then
        if lbl="$(key_press "${pats[@]}")"; then
          sleep 4
          if ui_dump && ui_find --has "${pats[@]}"; then
            echo "consent form still open after $lbl: $(ui_find --list)" >&2
            echo "tapped:$lbl>still_open"; return
          fi
          echo "tapped:$lbl"; return
        fi
        echo "keyboard fallback: focus never reached ${pats[0]}" >&2
      # 3. Decline only when the form has no direct decline button at all:
      #    Manage options -> Confirm choices (never when 2. applies: run
      #    47310806563 opened Manage options by mistake).
      elif [[ "$1" == decline ]] && lbl="$(ui_tap "${CONSENT_MANAGE[@]}")"; then
        sleep 3
        local end2=$(( $(date +%s) + 30 )) c
        while (( $(date +%s) < end2 )); do
          ui_dump && c="$(ui_tap "${CONSENT_CONFIRM[@]}")" && { sleep 3; echo "tapped:$lbl>$c"; return; }
          sleep 2
        done
      fi
    fi
    sleep 2
  done
  ui_dump && echo "consent_answer $1: no button found; on screen: $(ui_find --list); focus: $(focused | tr '\n' ' ')" >&2
  echo "notfound"
}

consent_absent() {   # no consent button in >= 3 readable dumps over 20 s -> "absent"
  local end=$(( $(date +%s) + 20 )) hit dumps=0
  while (( $(date +%s) < end )) || (( dumps < 3 && $(date +%s) < end + 40 )); do
    if ui_dump; then
      dumps=$((dumps + 1))
      if hit="$(ui_find "${CONSENT_ACCEPT[@]}" "${CONSENT_DECLINE[@]}" "${CONSENT_MANAGE[@]}")"; then
        echo "present:${hit#* * }"; return
      fi
    fi
    sleep 3
  done
  # A UI we could not read proves nothing: report it instead of "absent".
  if (( dumps < 3 )); then echo "unreadable:$dumps"; else echo "absent"; fi
}

us_optout() {   # US privacy form visible -> close it -> "seen:<label>>closed:<how>" | "seen:...>still_open" | "notfound"
  local end=$(( $(date +%s) + 60 )) seen="" c="" n
  while (( $(date +%s) < end )); do
    if ui_dump; then
      if [[ -z "$seen" ]]; then
        seen="$(ui_find "${US_FORM[@]}")" && seen="${seen#* * }" || seen=""
      fi
      if [[ -n "$seen" ]]; then
        # Labels go to the CI log (run 47291412765: no close label matched,
        # BACK left the form open and the app never got the closed callback).
        echo "us_optout labels: $(ui_find --list)" >&2
        for n in 1 2 3; do
          if app_in_front && ! ui_find "${US_FORM[@]}" >/dev/null; then echo "seen:$seen>closed:$c"; return; fi
          if lbl="$(ui_tap "${US_CLOSE[@]}")"; then c="${c}tap($lbl),"; else adb shell input keyevent KEYCODE_BACK; c="${c}back,"; fi
          sleep 3
          ui_dump || true
        done
        if app_in_front && ! ui_find "${US_FORM[@]}" >/dev/null; then echo "seen:$seen>closed:$c"; return; fi
        echo "us_optout labels after closing attempts: $(ui_find --list)" >&2
        echo "seen:$seen>still_open:$c"; return
      fi
    fi
    sleep 3
  done
  echo "notfound"
}

ad_finish() {   # wait for the test ad to finish, close it -> "closed:<how>" | "stuck"
  local start=$(date +%s) how="" lbl
  while (( $(date +%s) - start < ${1:-170} )); do
    if app_in_front; then echo "closed:${how:-by_itself}"; return; fi
    local t=$(( $(date +%s) - start ))
    if ui_dump; then
      # Never close a rewarded video early: "resume" if Google asks.
      if lbl="$(ui_tap "${AD_RESUME[@]}")"; then how="${how}resume($lbl),"; sleep 3; continue; fi
      if (( t >= 32 )) && lbl="$(ui_tap "${AD_CLOSE[@]}")"; then how="${how}tap($lbl),"; sleep 3; continue; fi
    fi
    if (( t >= 45 && t % 10 < 3 )); then adb shell input keyevent KEYCODE_BACK; how="${how}back,"; fi
    sleep 3
  done
  # Diagnostics only (run 47321914322, API 36: the ad filled, the reward was
  # granted, but it was never closed and nothing said why).
  local labels="(no dump)"; ui_dump && labels="$(ui_find --list)"
  echo "ad_finish stuck after 170 s; actions: ${how:-none}; focus: $(focused | tr '\n' ' '); labels: $labels" >&2
  adb exec-out screencap -p > "$OUT/ad_stuck-${CUR_JOURNEY:-x}-$(date +%s).png" 2>/dev/null || true
  echo "stuck:${how:-none}"
}

# Device actions a journey asks for with "LEGEND_E2E ACTION <name>"; the
# journey waits until files/e2e_action_done exists and reads its content.
do_action() {
  local result="done"
  echo "action $1 start ($(date +%T))"
  case "$1" in
    consent_accept)  result="$(consent_answer accept)" ;;
    consent_decline) result="$(consent_answer decline)" ;;
    consent_absent)  result="$(consent_absent)" ;;
    us_optout)       result="$(us_optout)" ;;
    ad_finish)       result="$(ad_finish 170)" ;;
    home)     # background the app, wait, bring the same task back
      adb shell input keyevent KEYCODE_HOME
      sleep 8
      adb shell am start -n "$ACTIVITY" >/dev/null ;;
    rotate)   # force landscape for a few seconds, then portrait again
      adb shell settings put system accelerometer_rotation 0
      adb shell settings put system user_rotation 1
      sleep 4
      adb shell settings put system user_rotation 0
      sleep 2 ;;
  esac
  result="$(tr -cd 'A-Za-z0-9 :>(),_-' <<<"$result" | head -c 200)"
  retry adb shell "run-as $PKG sh -c 'echo \"$result\" > files/e2e_action_done'"
  echo "action $1 done: $result"
}

# `logcat -c` fails on some images (API 26: "failed to clear the 'main'
# log", CI run 44458808071), so each journey reads logcat from a device-side
# start time instead of relying on a clear.
mark_log() {
  adb logcat -c >/dev/null 2>&1 || true
  SINCE="$(retry adb shell "date +'%m-%d %H:%M:%S.000'" | tr -d '\r')"
}
logs() { adb logcat -d -T "$SINCE" 2>/dev/null || true; }

retry() {
  local n
  for n in 1 2 3 4; do
    "$@" && return 0
    echo "retry $n: $*" >&2
    adb wait-for-device || true
    sleep 3
  done
  return 1
}

results=()
fail=0
clear_data
for j in "${JOURNEYS[@]}"; do
  CUR_JOURNEY="$j"
  # E2E_CLEAR_EACH=1: wipe app data before every journey (reproduces
  # "first launch right after a data clear", e.g. E2E_JOURNEYS repeated).
  if [[ "${E2E_CLEAR_EACH:-0}" == "1" ]]; then clear_data; fi
  start=$(date +%s)
  # Trigger file in the app's private files dir (debuggable build: run-as).
  # adb drops calls on loaded CI emulators; one failed call must not end the
  # whole run under `set -e` (run 44466657570 stopped after its first journey).
  retry adb shell "run-as $PKG sh -c 'mkdir -p files && echo $j > files/e2e_journey.txt'"
  mark_log
  retry adb shell am start -W -n "$ACTIVITY" >/dev/null
  verdict=""
  # Each request is keyed by its whole logcat line (time, pid, tid, text),
  # not by its position: on API 26 the small log buffer dropped the first
  # request of ads_real_consent_eea_decline, the second one moved to
  # position 0 and was taken as already done, so it never ran (runs
  # 47321879608, 47392677044).
  declare -A done_lines=()
  while (( $(date +%s) - start < TIMEOUT_S )); do
    while IFS= read -r line; do
      [[ -n "$line" && -z "${done_lines[$line]:-}" ]] || continue
      done_lines[$line]=1
      do_action "$(grep -oE "LEGEND_E2E ACTION [a-z_]+" <<<"$line" | awk '{print $3}')"  </dev/null   # adb would eat the loop input
    done < <(logs | grep -E "LEGEND_E2E ACTION [a-z_]+" | tr -d '\r' || true)
    verdict="$(logs | grep -oE "LEGEND_E2E (PASS|FAIL) $j.*" | head -1 | tr -d '\r' || true)"
    [[ -n "$verdict" ]] && break
    if (( $(date +%s) - start > 60 )) && app_dead; then
      verdict="LEGEND_E2E FAIL $j: app process died"
      break
    fi
    sleep 2
  done
  [[ -n "$verdict" ]] || verdict="LEGEND_E2E FAIL $j: no verdict within ${TIMEOUT_S}s"
  adb exec-out screencap -p > "$OUT/screencap/$j.png" || true
  logs > "$OUT/logcat/$j.txt"
  adb shell am force-stop "$PKG" || true
  secs=$(( $(date +%s) - start ))
  echo "$verdict (${secs}s)"
  grep -oE "LEGEND_E2E TAPSTATS.*" "$OUT/logcat/$j.txt" | tr -d '\r' | head -1 || true
  results+=("$j|$verdict|$secs")
  case "$verdict" in
    *" PASS "*) ;;
    *) fail=1
       # Case-insensitive: native crashes log as "F libc : Fatal signal …".
       # Two lists, so system log spam cannot push the app's own lines out.
       echo "---- $j: app lines from logcat (pid of $PKG, godot, LEGEND_E2E) ----"
       grep -E "LEGEND_E2E| godot |$PKG|SCRIPT ERROR|USER ERROR" "$OUT/logcat/$j.txt" \
         | grep -vE "GodotPluginRegistry: Registering|GL_MAX_FRAGMENT|Program linking|_display_error_with_code|_compile_specialization" | tail -60 || true
       echo "---- $j: system crash / kill lines from logcat ----"
       grep -iE "fatal|tombstone|backtrace|SIGSEGV|SIGABRT|ANR in|has died|am_kill|lowmemorykiller: Kill|lmkd|Killing|Force stopping|installd|PackageManager: (Install|Package|Update)" \
         "$OUT/logcat/$j.txt" | grep -vE "NamespaceManager|crashrecovery|Scheduling restart" | tail -40 || true
       # Storage and memory at the first failure (what filled /data, who uses RAM).
       if [[ -z "${_space_dumped:-}" ]]; then _space_dumped=1; "$(dirname "$0")/device_space.sh" "at-failure-$j" 0 || true; fi
       echo "---- $j: in-app step log ----"
       adb shell "run-as $PKG cat files/e2e/result_$j.txt" 2>/dev/null | tr -d '\r' | tail -60 || true
       echo "---- end $j ----" ;;
  esac
done

# In-app evidence (result files + viewport PNGs).
adb exec-out run-as "$PKG" tar -c -C files e2e 2>/dev/null | tar -x -C "$OUT/app" || echo "android_e2e: could not pull in-app evidence" >&2

# First-launch smoke without a trigger, on cleared data: the real product
# path, including the real UMP + Google Mobile Ads start-up with Google's
# test IDs (no live ads, nothing is clicked). The app must come up and stay up.
clear_data
mark_log
adb shell am start -W -n "$ACTIVITY" | tr -d '\r' | grep -E "Status|TotalTime|WaitTime" | sed 's/^/cold start: /' || true
sleep 30
if ! app_dead && ! logs | grep -qiE "FATAL EXCEPTION|Fatal signal"; then
  echo "LEGEND_E2E PASS cold_start_smoke"
  results+=("cold_start_smoke|LEGEND_E2E PASS cold_start_smoke|8")
else
  echo "LEGEND_E2E FAIL cold_start_smoke"
  logs | grep -iE "fatal|crash|tombstone|backtrace|SIGSEGV|SIGABRT|ANR in|has died|am_kill|godot|Ads|UserMessaging" | tail -80 || true
  results+=("cold_start_smoke|LEGEND_E2E FAIL cold_start_smoke: not running|8")
  fail=1
fi
adb exec-out screencap -p > "$OUT/screencap/cold_start.png" || true
logs > "$OUT/logcat/cold_start.txt"
adb shell am force-stop "$PKG"


# JUnit for the report gate / artifacts.
{
  n=${#results[@]}; failures=0
  for r in "${results[@]}"; do [[ "$r" == *"PASS"* ]] || failures=$((failures+1)); done
  echo '<?xml version="1.0" encoding="UTF-8"?>'
  echo "<testsuites><testsuite name=\"android_e2e\" tests=\"$n\" failures=\"$failures\">"
  for r in "${results[@]}"; do
    IFS='|' read -r name verdict secs <<<"$r"
    echo "  <testcase classname=\"android_e2e\" name=\"$name\" time=\"$secs\">"
    [[ "$verdict" == "LEGEND_E2E PASS"* ]] || \
      echo "    <failure message=\"$(echo "$verdict" | sed 's/[<>&\"]/_/g')\"/>"
    echo "  </testcase>"
  done
  echo "</testsuite></testsuites>"
} > "$OUT/junit.xml"

echo "screenshots: $(ls "$OUT"/app/e2e/*.png 2>/dev/null | wc -l) in-app, $(ls "$OUT"/screencap/*.png | wc -l) screencap"
if (( fail )); then echo "android_e2e: FAIL"; exit 1; fi
echo "android_e2e: PASS"
