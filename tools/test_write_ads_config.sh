#!/usr/bin/env bash
# Self-test for scripts/write_ads_config.sh: every bad input must FAIL and
# write nothing; good input writes the 13+ config. IDs here are made up
# (zeros) and assembled at runtime so no publisher-prefixed ID is committed.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
W="$ROOT/scripts/write_ads_config.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
P="ca-app-pub-$((1886828914694492))"
T="ca-app-pub-$((3940256099942544))"
APP="$P~0000000001"; RW="$P/0000000002"; IN="$P/0000000003"
n=0; bad=0
run() {  # expect(0|1) description env...
  local expect="$1" what="$2"; shift 2
  rm -f "$TMP/a.json"
  env -i PATH="$PATH" "$@" bash "$W" "$TMP/a.json" >/dev/null 2>&1; local rc=$?
  n=$((n + 1))
  if [[ "$expect" == 0 && $rc -eq 0 && -s "$TMP/a.json" ]] || [[ "$expect" == 1 && $rc -ne 0 && ! -e "$TMP/a.json" ]]; then
    echo "PASS  $what"
  else
    echo "FAIL  $what (rc=$rc)"; bad=1
  fi
}
ok=(ADMOB_APP_ID="$APP" ADMOB_REWARDED_HINT_UNIT_ID="$RW" ADMOB_INTERSTITIAL_UNIT_ID="$IN" ADMOB_CONSENT_MESSAGES_PUBLISHED=true)
run 0 "all four variables valid" "${ok[@]}"
run 1 "no variables at all"
run 1 "app id missing" "${ok[@]:1}"
run 1 "rewarded unit missing" "${ok[0]}" "${ok[@]:2}"
run 1 "interstitial unit missing" "${ok[@]:0:2}" "${ok[3]}"
run 1 "consent flag missing" "${ok[@]:0:3}"
run 1 "consent flag not 'true'" "${ok[@]:0:3}" ADMOB_CONSENT_MESSAGES_PUBLISHED=false
run 1 "Google test app id" "${ok[@]}" ADMOB_APP_ID="$T~3347511713"
run 1 "Google test rewarded unit" "${ok[@]}" ADMOB_REWARDED_HINT_UNIT_ID="$T/5224354917"
run 1 "Google test interstitial unit" "${ok[@]}" ADMOB_INTERSTITIAL_UNIT_ID="$T/1033173712"
run 1 "another publisher" "${ok[@]}" ADMOB_APP_ID="ca-app-pub-1111111111111111~1"
run 1 "unit id given as app id" "${ok[@]}" ADMOB_APP_ID="$RW"
run 1 "app id given as unit id" "${ok[@]}" ADMOB_REWARDED_HINT_UNIT_ID="$APP"
run 1 "same unit for both formats" "${ok[@]}" ADMOB_INTERSTITIAL_UNIT_ID="$RW"
run 1 "trailing junk" "${ok[@]}" ADMOB_APP_ID="$APP x"
env -i PATH="$PATH" "${ok[@]}" bash "$W" "$TMP/a.json" >/dev/null 2>&1
if python3 - "$TMP/a.json" "$APP" "$RW" "$IN" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d == {"app_id": sys.argv[2], "rewarded_unit": sys.argv[3], "interstitial_unit": sys.argv[4],
             "audience": "adult", "consent_configured": True}, d
PY
then echo "PASS  written JSON is the 13+ release config"; else echo "FAIL  written JSON"; bad=1; fi
n=$((n + 1))
echo "test_write_ads_config: $n cases, $([[ $bad == 0 ]] && echo all passed || echo FAILURES)"
exit $bad
