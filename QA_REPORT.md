# QA report — Legend Arrow 0.3.1 (versionCode 6) — hotfix: Barkhide Wyvern "never completes" (D-69, D-70)

> **Release status (0.3.1): READY** — all gates PASS except the API 36 emulator real-ad journeys (Google "No fill"), the owner-accepted exception D-67. The Samsung Galaxy S26 Ultra check is post-release verification (D-70): **BLOCKED** until the reporter updates from Google Play.

Scope: only the board-visibility fix (`scripts/ui/board_view.gd`; test-only `Ui.dp` density hook) and the version bump. Nothing else from 0.3.0 changed (no ads, rules, timing or content change).

| # | Check | Result | Evidence |
|---|---|---|---|
| H1 | Reproduction before the fix (0.3.0 code + new journeys): API 34 and API 36 (Android 16 image) at 1080x2340 / 450 dpi, with Google's SDK (TEST IDs, interstitial due and loaded on API 34) and with the no-ads provider | **FAIL as reported**: "barkhide_wyvern: board shows no arrow while 1 remain [a02] (zoom 1.289)" | [CI run 47606911532](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47606911532) on `90211a2`; desktop capture `docs/qa/hotfix_0_3_1/before_*.png` |
| H2 | Regression tests fail on 0.3.0 | PASS (they fail): `test_board_visibility.gd` 7 of 10, `test_board_fit.gd` 620 level x profile x seed failures | local runs with `board_view.gd` from `main` |
| H3 | All 100 levels x 9 profiles (S26 Ultra 450/600 dpi, 720p, 360 dp, 20:9, 21:9, foldable cover + inner, 7" + 11" tablets), 3 random orders: finished with no pan and no hint | PASS (0 failures) | `tests/content/test_board_fit.gd`; report `docs/qa/hotfix_0_3_1/board_fit.md` |
| H4 | Levels fully on screen at start (information; D-48 kept by the owner, D-70) | phones 8-10 / 100, foldable inner 36, 7" tablet 35, 11" tablet 100 | same report |
| H5 | Frame timing: exits finish exactly once for deltas 0, 1/240, 1/120, 1/60, 0.25, 5 s (normal and reduced motion) | PASS | `test_exit_completes_once_for_any_frame_delta` |
| H6 | Completion with an interstitial due: real puzzle screen at S26 Ultra layout, with ads (mock SDK) and no-ads provider, no pan, no hint → Results | PASS | `test_phone_screen_completes_*` |
| H7 | GUT suite | PASS 284/284 | [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908), job "Godot import, script check and tests"; local `scripts/verify_all.sh` |
| H8 | E2E World 1 played as a player (on-screen taps only, no hints), all 10 dragons to Results + awakening, 1080x2340 / 450 dpi | PASS on API 34 and API 36, `ads_real_w1_player` + `w1_player_noads` | [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908) |
| H9 | All existing journeys (regression) | PASS on API 26 / 34 / 36 except D-67 (API 36 `ads_real_rewarded`, `ads_real_interstitial`: "No fill") | [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908) |
| H10 | Desktop E2E phone + tablet, screen matrix P1-P7, Kotlin plugin, store assets | PASS | [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908) |
| H11 | AAB rehearsals: versionCode 6 / 0.3.1, package unchanged | PASS ("versionCode is 6") | [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908), job "Export Android debug APK" |
| H12 | Samsung Galaxy S26 Ultra (reporter), World 1 dragon 6 after updating from Google Play | **BLOCKED** (post-release verification, D-70) | — |

# 0.3.0 report (kept for reference)

# QA report — Legend Arrow 0.3.0 (versionCode 5) — real AdMob ads

> **Release status (0.3.0): READY — all gates PASS except the API 36 emulator real-ad gate, which FAILS (Google "No fill") and is accepted by the owner as an exception (D-67); its condition, the owner's Lenovo tablet check, PASSED on 2026-12-05.**
>
> Original finding: On the API 36 tablet emulator (profile P6) Google answered **"No fill"** to every test-ad request (rewarded and interstitial) in 6 consecutive CI runs (each on a new commit; none were reruns), so the real-SDK rewarded and interstitial journeys there FAIL. Everything else below is PASS except the physical-tablet checks (BLOCKED, owner). Do not build the release AAB until the owner decides on this gate (see "Open gate" below). The 0.2.1 report is kept below.

Statuses: **PASS** = executed with assertions, evidence cited; **FAIL**; **BLOCKED** = needs something outside this repository; **NOT RUN**. A workflow file is not evidence.

**Evidence run:** [CI run 47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38` — Godot tests, Kotlin plugin, Play assets, screen matrix, desktop E2E (phone + tablet), Android export + both AAB rehearsals, emulators API 26 / P1 and API 34 / P3: **green**; emulator API 36 / P6: **red** (only the two real-SDK ad journeys, "No fill"). Local: `scripts/verify_all.sh` 273/273 GUT tests, `tools/test_write_ads_config.sh` 16/16.

## 0.3.0 ads gates (`docs/ADS_V0_3.md` §6, T1–T17)

Real-SDK journeys (`ads_real_*`) run Google Mobile Ads 24.4.0 + UMP 3.2.0 in the **debug** APK with Google's **test IDs only** and UMP debug geography (D-65). Mock journeys and GUT tests use the mock provider.

| # | Check | API 26 phone (P1) | API 34 phone (P3) | API 36 tablet (P6) | Other evidence |
|---|---|---|---|---|---|
| T1 | EEA: GDPR form **appears** at first launch; accept → `TCF purpose 1 = 1`; decline → `0`; game playable after each | PASS | PASS | PASS | journeys `ads_real_consent_eea` / `_eea_decline`; values printed in earlier runs, e.g. 47287091265 (API 26): `status=obtained gdpr_applies=1 tcf_purpose_1='1'` / `'0'` |
| T2 | Settings → Privacy options reopens the form; the changed choice is applied without restart (purpose 1 flips, back on Settings, playable) | PASS | PASS | PASS | same journeys (second half) |
| T3 | Outside regulated regions: no form (≥ 3 readable screen dumps), `not_required`, ads allowed, playable, Privacy options shows the game's page | PASS | PASS | PASS | `ads_real_consent_other` |
| T4 | Regulated US state: no form at launch; Settings → Privacy options opens Google's "My data preferences" (sell/share opt-out) form; "Save and close" closes it and the game gets the callback | PASS | PASS | PASS | `ads_real_consent_us` |
| T5 | Rewarded (real test ad): watched to the end → exactly one hint, one receipt, on disk; result `rewarded` | PASS | PASS | **FAIL** (No fill; accepted by owner, D-67) | `ads_real_rewarded` round 1; GUT `test_ad_service.gd`, `test_ads_flow.gd` |
| T5b | Tapping "Watch ad" while the background preload is still loading shows the ad (**bug found by the real SDK and fixed**: before, the tap did nothing) | PASS (real SDK) | PASS (real SDK) | — | GUT `test_watch_while_background_preload_is_loading` (fails without the fix), `test_cancel_while_preload_loading_never_pops_up` |
| T6 | No fill / offline: "No ad available. You can keep playing.", no retry loop, game playable | — | — | PASS (**real SDK**: Google's No fill → `NoAdSheet`, run 47291412765) | GUT `test_ad_unavailable_fallback_keeps_playing`, `test_retry_becomes_available_after_cooldown`; mock journey `hint_ad` (all 3 emulators + desktop) |
| T7 | App backgrounded during a real ad and reopened: one SDK verdict, hint = receipt = verdict (0 or 1), never two, no crash | PASS | PASS | **FAIL** (No fill; accepted by owner, D-67) | `ads_real_rewarded` round 2 (Android ends the ad when the app is relaunched from the launcher → no reward, which is correct) |
| T8 | Puzzle timer holds during a full-screen ad: puzzle time at the ad's start and end signals differ by ≤ one 250 ms tick, and runs again after | PASS | PASS (`+0 ms`, run 47295881394) | **FAIL** (No fill; accepted by owner, D-67) | GUT `test_timer_holds_during_an_interstitial`; `test_interstitial_flow.gd` |
| T9 | Never during tutorial, puzzle, awakening, launch/resume, Back | PASS (cadence) | PASS (cadence) | PASS (cadence) | GUT `test_interstitial_flow.gd` (real screens: Back on the dragon page, tutorial, puzzle, awakening), `test_only_the_two_slots` |
| T10 | 1st–3rd first-time dragon: no interstitial; 4th → one at Continue on its page; counter resets; real test interstitial shown after the 120 s launch gate; next puzzle's timer not started | PASS (real) | PASS (real) | **FAIL** (real: No fill; accepted by owner, D-67) / PASS (mock cadence) | `ads_real_interstitial`, `cadence_a`, `cadence_b`; GUT `test_no_ad_before_the_fourth_dragon_then_one_after_it` |
| T11 | Replays never count | PASS | PASS | PASS | `cadence_a`; GUT `test_counter_counts_first_time_dragons_only` |
| T12 | ≥ 180 s after any full-screen ad (rewarded included); a skipped due ad shows at the next slot (Results → Next) | PASS | PASS | PASS | `cadence_b`; GUT `test_180_seconds_after_a_rewarded_ad`, `test_180_seconds_between_interstitials_and_no_session_cap` |
| T13 | Not in the first 120 s after launch | PASS (real: waited for the gate) | PASS (real) | — | GUT `test_due_ad_waits_for_launch_gate_and_load_and_stays_due`, `test_not_in_the_first_120_seconds_after_launch` |
| T14 | Only if loaded: no wait, ad stays due | — | — | — | GUT `test_not_loaded_means_no_ad_and_no_wait` (real screens), `test_show_failure_keeps_the_ad_due` |
| T15 | Counter survives kill/relaunch | PASS | PASS | PASS | `cadence_a` → kill → `cadence_b`; GUT `test_counter_persists_in_the_save` (incl. 0.2.x saves) |
| T16 | No banner, no app-open ads | — | — | — | GUT `test_never_banner_or_app_open`; the plugin has no banner/app-open code |
| — | Tablet-size layout with the real SDK (1600×2560, 320 dpi, on API 34) | | PASS: `ads_real_rewarded`, `ads_real_interstitial` | | step "real-ads-tablet-size" |
| — | Request settings: 13+ (no child-directed / under-age tags), max rating **T**, debug geography only in test configs | | | | GUT `test_shipped_audience_is_13_plus_teen_rating`, `test_debug_geography_only_in_test_configs`; Kotlin `AdSettingsTest` (21 core tests, CI job "Kotlin ads plugin") |

### T17 — release AAB rehearsal with ads (the real `ADMOB_*` repository variables, throwaway signing key): PASS
[CI run 47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38`, job "Export Android debug APK", step "Release AAB rehearsal with ads":
- `write_ads_config.sh` accepted the 4 variables (publisher pub-1886828914694492, audience 13+, consent messages published); its 16-case self-test (missing variable, test ID, other publisher, swapped IDs, consent flag) PASS.
- `versionCode=5 versionName=0.3.0 targetSdk=36`; bundletool validate; not debuggable; arm64-v8a + armeabi-v7a; universal APK passes `check_apk` (16 KB ELF alignment + zip offsets, signature).
- Manifest AdMob app id = the owner's; `ads_release.json` packaged; `config/ads_test_ids.json` **not** packaged; the scan finds both owner unit IDs (positive control) and **no Google test ID anywhere in the bundle**; the only other AdMob-shaped string is UMP 3.2.0's all-zero placeholder, traced to `user-messaging-platform-3.2.0.aar` in the build's Gradle cache.
- Permissions exactly = `tools/permissions_with_ads.txt` (INTERNET, ACCESS_NETWORK_STATE, VIBRATE, WAKE_LOCK, FOREGROUND_SERVICE, AD_ID); no Privacy Sandbox permissions.
- arm64 download 48.8 MB (≤ 120 MB). Signing certificate SHA-256 printed (throwaway key — not the upload key).
- `check_no_secrets.sh` PASS (no keystore, `ads_release.json` or real AdMob ID tracked) before and after the build.
- Without-ads rehearsal also PASS (versionCode 5, no ads code, no AD_ID, exact `permissions_no_ads.txt`, 45.6 MB).

### Existing journeys (regression)
All 13 journeys + first-launch smoke PASS on API 26, 34 and 36; desktop E2E phone + tablet PASS (incl. `cadence_a`/`cadence_b` on fresh data); screen matrix 20 screens × P1–P7 PASS ([CI run 47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38`).

### Physical device
Owner's Lenovo tablet, `docs/DEVICE_TEST.md` Part C: **PASS (owner, 2026-12-05)** — Lenovo Tab P12 (TB370FU), Android 15, ZUI 17.0.406, Canada; debug APK from CI run 47321914322 (same game code as the PR head). Part C: (1) no consent form at launch (non-EU) PASS; (2) no ad after dragons 1–3 PASS; (3) interstitial "Test Ad" after the 4th new dragon, closed with X, back to the next puzzle PASS; (4) 3 free hints, then a rewarded ad watched to the end, closed with X, exactly 1 hint PASS; (5) no ad during puzzle, tutorial, awakening or Back PASS; (6) Settings → Privacy options shows the game's privacy page (non-EU) PASS. The X close of both ad formats works on a real Android 15 tablet, so the single API 36 emulator "ad not closed" result (run 47321914322) is attributed to the harness/emulator, not the game. Not covered on the device: the EEA consent form and the US-state form (Canada is neither); those are covered by the emulator journeys on API 26/34/36.

### Open gate (owner decision)
API 36 tablet emulator: Google's ad servers returned **No fill** for every test-ad request in runs 47291412765, 47295881394, 47300756262, 47305566955, 47310806563 and 47316426792 (`rewarded_error='no_fill: No fill.'`, `interstitial … error='no_fill: No fill.'`). Consent (UMP) works on the same emulator. The same ad journeys PASS on API 26 and API 34, also at tablet size. The checks were not changed, skipped or retried. Options: (a) accept the API 26/34 + tablet-size evidence plus a physical-tablet check, (b) keep the gate until API 36 fills (no code change can force it), (c) another tablet emulator image. Not my call.

### Owner decision on the open gate (D-67)
Owner chose **(a)** on 2026-12-04: the API 26, API 34 and API 34 tablet-size real-ad passes are accepted in place of API 36. The API 36 job stays in CI and its rows above stay **FAIL**. **Release is conditional on the owner's Lenovo tablet check** (`docs/DEVICE_TEST.md` part C): **PASSED 2026-12-05 — D-67 condition met.**

### Latest evidence: `57e83a1` (harness fixes, D-68)
[PR run 47397917102](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47397917102) and [push run 47397907443](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47397907443), same commit, both complete:
- API 26 / P1: **32/32 PASS** in each run (13 journeys, smoke, cadence, all 6 `ads_real_*`, 6× fresh install repeat). The `ads_real_consent_eea_decline` host-action bug is fixed.
- API 34 / P3: **28/28 PASS** in each run, incl. real rewarded + interstitial at tablet size (1600×2560, 320 dpi). The install-broadcast kill did not recur ("package broadcasts: idle" before the first launch).
- API 36 / P6: 23 PASS (all journeys, cadence, all 4 consent journeys); `ads_real_rewarded` and `ads_real_interstitial` **FAIL — Google "No fill"** in both runs (owner-accepted exception, D-67). The one "ad filled but not closed" result (run 47321914322) has not recurred; the stuck-ad diagnostics stay in place.
- All other jobs green (Godot tests, Kotlin plugin, desktop E2E, screen matrix, export + both AAB rehearsals).
- Debug APK for the owner's tablet check: [artifact legend-arrow-debug-apk of run 47397917102](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47397917102/artifacts/15875738499) (test ad IDs; expires 2027-03-04).

### Final PR CI: `da21373` (merge condition met)
[PR run 47461929458](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47461929458), [push run 47461923930](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47461923930): all non-emulator jobs, API 26 and API 34 **green in both**. API 36: rewarded + interstitial **FAIL (Google No fill)** in both; in the push run also `ads_real_consent_eea` **FAIL** — Google's UMP consent-info request returned `Error making request.`, so no form appeared (the game stayed playable without ads, as designed). The owner accepted it under D-67 on 2026-12-05; the check is unchanged. Consent-request retry → 0.3.1 backlog (`docs/ROADMAP.md`).

### Runs on the PR head `f59729a` (docs-only commit; same app code as `8915a38`)
- [PR run 47321914322](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47321914322): all jobs green except API 36 / P6. On API 36 Google **filled** this time: the rewarded test ad played and the reward was granted (`reward_state=REWARDED`), but the ad was still on screen after 170 s and the harness could not close it (`ad_finish -> stuck`); the interstitial journey failed the same way. **FAIL, cause not yet known** — this is not "No fill". Diagnostics added (screen labels, focus, screenshot on `stuck`). The owner's tablet check includes closing both ads by hand.
- [Push run 47321879608](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47321879608), same commit: API 26 `ads_real_consent_eea_decline` **FAIL** — the host's `consent_accept` action (reopened privacy-options form) never returned, no log line; the same journey PASSED on API 26 in the PR run and in 47316426792. Intermittent; host calls to `uiautomator` are now time-bounded and logged. API 36: No fill again. API 34: green.
- Nothing was rerun by hand.

### Bugs found and fixed in phase 2
- **Watch ad during a background preload did nothing** (since M3; mock loads instantly). Fixed in `AdService.watch_for_hint`; regression tests above.
- Release-check paths: Godot packs game files in the install-time asset pack, so the old "no tests/tools/docs packaged" check could never fail; now checks the pack and requires ≥ 100 files in it.
- Interstitial load failures are now logged with Google's error code.

---

# 0.2.1 / v0.2 report (kept for reference)

## 0.2.1 changes (scope: save hardening, storage-full message, manifest, release cache)

| Check | Result | Evidence |
|---|---|---|
| Save never promotes an empty, short, stale or missing tmp; main stays the previous save | PASS | [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`: 257/257 tests; `tests/unit/test_save_repository.gd` (truncate, stale, missing; legacy baseline still shows the 0.2.0 defect) |
| Save retried at once and in the background until it lands; saved stars and time = shown | PASS | [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`; `tests/integration/test_game_flow.gd::test_completion_saved_even_if_the_first_write_fails` |
| Real full filesystem (tmpfs, ENOSPC): 0.2.0 path still fails, new path keeps the save, reports the error, raises the message and recovers after space is freed | PASS | [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`, step "Real disk-full save check": baseline `second_write_err=0 main_readable=false load_source=2 recovered=true` (0.2.0 defect reproduced); fixed `second_write_err=13 main_readable=true load_source=0 recovered=false has_forest_drake=true storage_message=true space_left=4096`; recovery `write_err=0 has_big=true storage_message=false` |
| "Storage full" message: full storage, low storage (< 10 MB), recovery after space is freed, no message with normal storage, never during an awakening, never blocks input | PASS | [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`; `tests/unit/test_storage_status.gd` (10/10), `tests/integration/test_game_flow.gd` (storage tests) |
| Message on every profile | PASS | [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`, job "Screen matrix (20 screens x P1-P7)"; screen 20 in `docs/qa/screens/P1..P7`, `docs/qa/VISUAL_QA.md` |
| `android.hardware.screen.portrait` not required; no feature required unintentionally | PASS | [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`: debug APK "required features: android.hardware.faketouch", "not-required features: android.hardware.screen.portrait", both checks PASS; the universal APKs of both AAB rehearsals pass `check_apk` |
| versionCode 4 / versionName 0.2.1 in APK and both AABs | PASS | [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`: `versionCode=4 versionName=0.2.1` in the APK and both AABs, "PASS versionCode is 4" |
| Release workflow falls back to an older Gradle cache on a miss | PASS | [Release AAB run #4](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44954485830) (version_code 4, without-ads, main `2c9c909`, 1m59s): exact key `gradle-release-5ea43f54…` missed (0.2.1 changed its inputs); restored through restore-keys from `gradle-release-43df1ba5…` (650 MB, release run #3), export done in 30 s, all AAB checks PASS. The second fallback (CI's `gradle-export-*` cache) was not needed in this run (D-54) |

CI: all 10 jobs green in both runs. Local runs: `scripts/verify_all.sh` 257/257 tests, coverage gate PASS, `scripts/enospc_check.sh` PASS, `scripts/screen_matrix.sh` 20 screens x 7 profiles.

## 9.1 Content and rules
| Check | Result | Evidence |
|---|---|---|
| Roster = `docs/ART_PROMPTS.md` verbatim (10 worlds × 10 dragons, ids, names, order) | PASS | `tools/roster.py --check` in CI `godot-tests` |
| 100 puzzles, one per dragon, all certified (validator, solvable, legal first move, recorded solution replays) | PASS | `tests/content/test_packaged_content.gd`, inside the 236 tests |
| Difficulty rises world by world (depth and blocked-at-start strictly increase) | PASS | strict monotonic test (never relaxed); table below |
| English only (no Spanish locale, strings or store text) | PASS | `tools/check_english_only.py` (self-test + scan), CI |
| Every UI string key exists | PASS | `tools/check_strings.py`, CI |
| Save migration v1/v2 → v3 with a **real v0.1.1 save** | PASS | `tests/fixtures/save_v0_1_1.json`, migration tests |
| Timer: holds (pause, dialogs, ad, background), tick clamp, 10 h cap; stars 3/2/1 by par and hints; bests only improve | PASS | unit tests + E2E `replay_times`, `background_resume` |

### Difficulty and par by world (`tools/campaign_report.gd`)
| World | Arrows | Avg depth | Avg blocked at start | Par (s) | Seeds |
|---|---|---|---|---|---|
| 1 Mistwood | 6–12 | 4.4 | 5.5 | 20–28 | 110, 130, 138, 36, 73, 79, 89, 102, 122, 114 |
| 2 Moorland Hollows | 10–17 | 5.4 | 7.4 | 25–36 | 1, 73, 75, 124, 30, 113, 114, 17, 30, 81 |
| 3 Riverstone Gorge | 14–23 | 5.7 | 9.4 | 31–44 | 114, 26, 86, 133, 36, 86, 115, 122, 134, 117 |
| 4 Cloud Peaks | 18–28 | 6.5 | 10.9 | 38–54 | 104, 202, 221, 160, 63, 168, 224, 112, 189, 87 |
| 5 Frostfall Reach | 22–33 | 6.7 | 14.0 | 45–60 | 108, 14, 61, 2, 15, 9, 42, 51, 75, 14 |
| 6 Ashen Wastes | 25–39 | 6.8 | 15.0 | 48–68 | 211, 106, 9, 42, 34, 24, 71, 217, 6, 23 |
| 7 Tidewrack Coast | 29–44 | 7.2 | 19.0 | 53–75 | 233, 183, 48, 51, 53, 52, 128, 19, 33, 10 |
| 8 Stormcrown Heights | 33–49 | 7.3 | 21.9 | 60–84 | 17, 9, 51, 131, 39, 176, 184, 162, 224, 27 |
| 9 Obsidian Depths | 37–55 | 7.6 | 25.0 | 66–91 | 6, 207, 12, 82, 108, 152, 192, 11, 229, 40 |
| 10 Ancient Highlands | 41–60 | 7.9 | 29.3 | 71–99 | 11, 43, 6, 117, 223, 4, 220, 190, 39, 57 |

Par = 5 s + 1.4 s per arrow + 1.2 s per dependency level, rounded up to a whole second (D-46). 3★ = within par with no hints; 2★ = within 2× par; 1★ = completed.

## 9.2 Automated tests
| Area | Result | Detail |
|---|---|---|
| Import + compile all scripts | PASS | 92 scripts, 0 errors (`check_scripts`) |
| GUT unit, property, content and integration tests | PASS | **236 / 236**; 0 failed, pending or assertion-free; empty discovery fails the gate |
| Line coverage: puzzle, solver, progression, timer, stars (target 90%) | PASS | 94.3% |
| Line coverage: save and reward (target 80%) | PASS | 95.0% |
| Kotlin ads plugin: JUnit + lint | PASS | CI `android-ads-plugin` |
| Art import checks | PASS | `tools/art/test_import_art.py`, 10 tests, CI `store-assets` |
| Desktop E2E, phone 720×1280 and tablet 1200×1920 | PASS | 11/11 journeys each (incl. `replay_times`, `world_unlock`, `memory_transitions`); CI artifacts `e2e-desktop-phone`, `e2e-desktop-tablet`, gameplay video |

## 9.3 Android emulator E2E (journeys 1–9 of the prompt, and more)
Journeys:
- `fresh_install`
- `partial_a` → force-stop → `partial_b`
- `blocked_undo`
- `hint_ad`
- `awakening_replay`
- `settings_a` → `settings_b`
- `replay_times` (slow → fast → slow: bests only improve)
- `background_resume` (Home key, ~8 s away)
- `rotate` (forced landscape)
- `world_unlock`
- `memory_transitions`
- the first-launch smoke check with the real UMP + Google Mobile Ads start-up (Google test IDs, nothing clicked)

| Emulator | Result | Evidence |
|---|---|---|
| API 26 (Android 8.0) / P1 720×1280 @320, 3 GB RAM | **PASS with known limitation**: 13/13 journeys + smoke (runs 44470278817, 44554390772; run 44577702952 passed on its one re-run). The intermittent save mismatch on this emulator happens when its storage is full. In run 44577702952 the shipped save code reported success while writing a 0-byte save. **Known limitation for 0.2.0, fixed for 0.2.1** (`docs/qa/SAVE_INVESTIGATION.md`) | run 44554390772, artifact `e2e-android-api26-P1` |
| API 34 (Android 14) / P3 Pixel 6 1080×2400, punch-hole | **PASS**: 13/13 journeys + smoke | run 44464519633 job 135361615190, artifact `e2e-android-api34-P3` |
| API 36 (Android 16) / P6 1600×2560 @320 tablet | **PASS**: 13/13 journeys + smoke | run 44464519633 job 135361615219, artifact `e2e-android-api36-P6`. Earlier fail (run 44462316343): `background_resume` read the clock when it *asked* for the Home key, which CI presses up to 2 s later. It now reads the clock at the app's own pause and resume and requires ≤ 300 ms drift across ≥ 5 s away (stricter than the old 2.5 s). |

Harness issues CI found and fixed in this milestone:
- **0.2.1, harness:** `pm clear` took effect up to ~25 s after the command returned on the CI emulators (run 44934453130, API 34: the game was killed and its data wiped 18 s into the first journey; the same shape as the 0.2.0 API 26 "save missing right after install + pm clear"). `scripts/android_e2e.sh` and `scripts/measure_device.sh` now reset app data synchronously: force-stop, wait until the process is gone, delete the app data with `run-as`, check it is empty.
- **Game bug found by the API 36 tablet emulator (fixed, DECISIONS D-51):** a quick tap could be dropped as a "long press" when a slow frame fell between the press and the release (run 44595886933: the tutorial step never finished, so Next stayed disabled). Press time now counts at most 0.1 s per frame. A real player could hit it on a slow device during a stutter: the arrow would not move and they would have to tap again. Regression test: `tests/integration/test_board_input.gd`. The E2E harness now fails at the dropped tap itself and logs press-to-release timing per journey (`TAPSTATS`).
- `logcat -c` fails on the API 26 image, which ended the run. Logs are now read from a device timestamp.
- The emulator save carries over between journeys, so a launch can (correctly) replay an unwatched awakening. Journeys now watch it out first (`reach_home`).

## 9.4 Screens on every profile
| Check | Result | Evidence |
|---|---|---|
| 20 screens × P1–P7 (0.2.1: + "Storage full" message), with simulated status bar, cutout or notch, and nav or gesture bar | PASS (captured and reviewed) | `docs/qa/screens/`, `docs/qa/screen_matrix.png`, CI artifact **screen-matrix** (job 135352925942) |
| Review: nothing under system bars, no clipping or overlap, Larger text, tablets, tall phones | PASS after one fix | `docs/qa/VISUAL_QA.md`. Fixed: with Larger text, the level-select title ran into the "Worlds" link (`Ui.top_bar`). |
| Touch targets on the largest boards | PASS (by design) | Cells ≥ 40 dp with a 48 dp touch band; big boards open zoomed with pan on phones (D-48) |

## 9.5 Performance, memory and size
Emulator numbers are **indicative only**: x86_64 emulators with the SwiftShader *software* GPU, not device evidence.

| Check | Result | Detail |
|---|---|---|
| Only the current dragon's full image in memory; thumbnails cached; freed on leaving detail | PASS | unit test (detail frees its texture) + `memory_transitions` |
| Memory settles over 20 level-list / dragon-detail / bestiary transitions (≤ 10% over warmed baseline, no node growth) | PASS | `memory_transitions` on desktop (55.1 → 55.1 MB, nodes flat), API 26/P1 and API 34/P3 |
| Cold start to first frame (budget 5 s) | indicative PASS | API 26: 581–701 ms; API 34: 891–1102 ms; API 36 tablet: 1066–1205 ms (`am start` TotalTime) |
| Peak PSS (budget 300 MB puzzle / 400 MB awakening) | indicative | API 26: 149 MB; API 34: 185 MB; API 36 tablet: 192 MB |
| Frame time p95 (budgets 16.7 ms puzzle, 33.3 ms awakening) | **BLOCKED** (numbers need the optional Part B run) | Real device: no lag over a 15-minute session on the owner's tablet (item 13, PASS). The software-GPU emulator figures (API 26 puzzle 66.9 / awakening 36.0 ms) say little about a real GPU |
| arm64 download ≤ 120 MB with all 100 images | PASS | bundletool `get-size`: arm64-v8a **48.8 MB** (with ads), 45.6 MB (without ads); armeabi-v7a 50.2 / 47.0 MB; x86_64 50.2 / 47.0 MB |
| Debug APK (all test ABIs incl. x86_64) | info | 177 MB; SHA-256 `548c88f2…07389b3` |

## 9.6 Physical device (owner's Lenovo tablet)
| Check | Result |
|---|---|
| Install via Google Drive and the manual checklist (`docs/DEVICE_TEST.md` items 1–15: three worlds, timer and stars, results, photoreal awakening, bestiary, pause/background/resume, sound, larger text, rotation, 15-minute session, battery/heat, progress kept after force-close) | **PASS**: all 15 items, owner-reported on her Lenovo Android tablet |
| `scripts/measure_device.sh` on the tablet (frame time, memory, start-up) | **BLOCKED** (optional Part B, not run). The 15-minute session on the tablet showed no lag and no crash (checklist item 13, PASS) |

## 9.7 Release build checks
Both AAB rehearsals: with ads (throwaway key, test ads config) and without ads (the `release.yml` "without-ads" path). Results from `aab_report.txt` (run 44462316343 job 135352925998; confirmed in run 44464519633 job 135359988799).

| Check | With ads | Without ads |
|---|---|---|
| bundletool 1.18.1 `validate` | PASS | PASS |
| versionCode 3 / versionName 0.2.0, package `com.mariaalejandraboada.legendarrow` | PASS | PASS |
| targetSdk 36 (Play needs ≥ 35) | PASS | PASS |
| arm64-v8a + armeabi-v7a native libs | PASS | PASS |
| 16 KB page size (ELF segments + zip offsets) on the universal APK built from the bundle | PASS | PASS |
| Not debuggable | PASS | PASS |
| No AD_ID / Privacy Sandbox permissions | PASS | PASS |
| **Merged-manifest permissions within the v0.1 baseline** (new check, `tools/permissions_allowlist.txt`; exact-match lists from 0.3.0, D-57) | PASS: INTERNET, ACCESS_NETWORK_STATE, VIBRATE, WAKE_LOCK, FOREGROUND_SERVICE | PASS: INTERNET, ACCESS_NETWORK_STATE, VIBRATE |
| No AdMob app id / ads code packaged | n/a | PASS |
| Release refuses Google test ad IDs | PASS (unit tests + `export_release.sh` guard for real releases; the rehearsal uses test IDs by design) | n/a |
| No keystores, keys or `ads_release.json` committed | PASS (`check_no_secrets`, CI `godot-tests`) | |
| Signing-certificate SHA-256 printed (and checked) | PASS: rehearsal key `28:C9:AD:F8:…:F2:AC:1B` | PASS: `22:05:70:67:…:AC:42:67:39` (throwaway keys; your upload key prints its own) |
| AAB checksums | `28db1588…be055432` (ads), `3a7309e9…72f75416` (no ads), run 44464519633; rehearsal keys only, **not for upload** | |

**Privacy and Data Safety:** v0.2 adds one thing, best times and star ratings. They stay in the local save as personal records, with no leaderboard, account or upload. `docs/privacy.html`, `docs/PRIVACY_POLICY.md` and `docs/DATA_SAFETY.md` are updated. **Play Console: no Data Safety answer changes**, since data kept only on the device is not "collected". Update the policy URL's page with the new `docs/privacy.html` (effective date and the sentence on best times).

## 9.8 Store graphics
| Check | Result | Evidence |
|---|---|---|
| 20 English files named by Play Console field: icon 512, feature 1024×500, 8 phone 1080×1920, 5 × 7" 1200×2133, 5 × 10" 1440×2560 | PASS | `tools/store_assets.py`: 20 expected, 20 present; sizes, format, no alpha, limits. CI artifact **play-store-assets** |

## Known limitations
- **Save on a completely full device (0.2.0 known limitation):** the save can report success while writing a 0-byte file, so the latest progress is lost on the next launch. Only a completely full device is affected. 0.2.0 ships to closed testing only; the fix on `save-hardening-experimental` must ship in 0.2.1 before any production release (`RELEASE_CHECKLIST.md` item 18).
- Frame-time budgets are unverified on real hardware (software-GPU emulators only) until the Lenovo run.
- Puzzle silhouettes resemble their dragon only loosely; accepted for v0.2 (D-50, `docs/ART_STATUS.md`).
- The live UMP consent form and live ads have never been shown or clicked in CI (test IDs, nothing clicked). Check manually before a with-ads release.
