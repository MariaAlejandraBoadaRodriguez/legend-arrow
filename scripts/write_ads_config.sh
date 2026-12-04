#!/usr/bin/env bash
# Writes res://ads_release.json (never committed) from the owner's GitHub
# Actions repository VARIABLES, after validating them (0.3.0, D-57/D-65).
# Used by release.yml (signed release) and by CI's with-ads AAB rehearsal, so
# both build exactly the same ads config.
#
#   ADMOB_APP_ID                       ca-app-pub-1886828914694492~NNNN
#   ADMOB_REWARDED_HINT_UNIT_ID        ca-app-pub-1886828914694492/NNNN
#   ADMOB_INTERSTITIAL_UNIT_ID         ca-app-pub-1886828914694492/NNNN
#   ADMOB_CONSENT_MESSAGES_PUBLISHED   true (EU + US state messages published)
#
# Fails (exit 1) if any variable is missing or malformed, if any value is a
# Google test ID, or if it belongs to another publisher. Values are never
# printed (they ship inside the app, but logs stay clean anyway).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/ads_release.json}"
PUB="ca-app-pub-1886828914694492"     # owner's AdMob publisher (D-55)
TEST_PUB="ca-app-pub-3940256099942544" # Google's sample publisher

fail=0
err() { echo "::error::$1" >&2; echo "!! $1" >&2; fail=1; }
need() {  # name, regex, what
  local v="${!1:-}"
  if [[ -z "$v" ]]; then err "$1 is not set (GitHub: Settings -> Secrets and variables -> Actions -> Variables)"; return; fi
  if [[ "$v" == *"$TEST_PUB"* ]]; then err "$1 is a Google TEST ID; a release needs the real one"; return; fi
  if [[ ! "$v" =~ $2 ]]; then err "$1 is not $3 of publisher $PUB"; fi
}
need ADMOB_APP_ID "^${PUB}~[0-9]+$" "an AdMob app ID"
need ADMOB_REWARDED_HINT_UNIT_ID "^${PUB}/[0-9]+$" "an AdMob ad unit ID"
need ADMOB_INTERSTITIAL_UNIT_ID "^${PUB}/[0-9]+$" "an AdMob ad unit ID"
if [[ "${ADMOB_REWARDED_HINT_UNIT_ID:-}" != "" && "${ADMOB_REWARDED_HINT_UNIT_ID:-}" == "${ADMOB_INTERSTITIAL_UNIT_ID:-}" ]]; then
  err "ADMOB_REWARDED_HINT_UNIT_ID and ADMOB_INTERSTITIAL_UNIT_ID must be two different ad units"
fi
if [[ "${ADMOB_CONSENT_MESSAGES_PUBLISHED:-}" != "true" ]]; then
  err "ADMOB_CONSENT_MESSAGES_PUBLISHED must be 'true' (EU + US state messages published in AdMob Privacy & messaging)"
fi
(( fail == 0 )) || exit 1

umask 077
cat > "$OUT" <<JSON
{
  "app_id": "$ADMOB_APP_ID",
  "rewarded_unit": "$ADMOB_REWARDED_HINT_UNIT_ID",
  "interstitial_unit": "$ADMOB_INTERSTITIAL_UNIT_ID",
  "audience": "adult",
  "consent_configured": true
}
JSON
echo "write_ads_config: ads_release.json written (publisher $PUB, audience 13+, consent messages published)"
