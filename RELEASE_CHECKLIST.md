# Release checklist — Legend Arrow 0.3.1 (versionCode 6), hotfix

> **Status: READY** once the hotfix PR is merged. Only exception: API 36 emulator real ads (D-67, owner-accepted).

| # | Item | Status | Evidence |
|---|---|---|---|
| 1 | versionCode 6 / versionName 0.3.1, package `com.mariaalejandraboada.legendarrow` (APK + both AAB rehearsals) | PASS | [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908) |
| 2 | Barkhide Wyvern freeze reproduced before the fix, gone after (emulator API 34 + 36, with and without ads) | PASS | [CI run 47606911532](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47606911532) (FAIL before), [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908) (PASS after) |
| 3 | Every level playable with no pan and no hint on 9 profiles | PASS | `docs/qa/hotfix_0_3_1/board_fit.md` |
| 4 | Full regression (GUT 284, desktop E2E, emulators, screen matrix) | PASS except D-67 | [CI run 47609142908](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47609142908) |
| 5 | Diff to 0.3.0 limited to the fix + version (no ads/consent change; consent retry stays in 0.3.2) | PASS | PR diff |
| 6 | Release AAB with-ads, version_code 6 (`release.yml`) | Owner, after merge | `aab_report.txt` |
| 7 | Post-release: reporter's Samsung Galaxy S26 Ultra, World 1 dragon 6 completes after the Play update | BLOCKED (post-release, D-70) | — |

# 0.3.0 checklist (kept for reference)

# Release checklist — Legend Arrow 0.3.0 (versionCode 5), real AdMob ads

> **Status: READY.** Item 4 FAILS on the API 36 tablet emulator only (Google No fill), accepted by the owner (D-67); its condition, item 11 (owner's Lenovo tablet), PASSED on 2026-12-05. Latest PR CI: runs 47410919838 / 47410906719 on `8ce7e3c`, all green except API 36 (No fill). Details: `QA_REPORT.md`. Latest evidence: runs 47397917102 / 47397907443 on `57e83a1` (API 26 + 34 green, API 36 No fill only). Earlier evidence run [47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38`.

| # | Item | Status | Evidence |
|---|---|---|---|
| 1 | versionCode 5 / versionName 0.3.0, package `com.mariaalejandraboada.legendarrow` (APK + both AABs) | PASS | [47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38`: "versionCode is 5" in both rehearsals |
| 2 | 13+ requests: no child-directed / under-age tags, max ad content rating T; advertising ID declared | PASS | GUT + Kotlin `AdSettingsTest`; AAB "advertising-ID permission declared" |
| 3 | UMP consent: EEA form appears, accept/decline applied, changeable from Settings; non-EEA no form; US state opt-out from Settings | PASS (API 26, 34, 36) | `ads_real_consent_*`, [47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38` |
| 4 | Rewarded hint (exactly once, timer held, backgrounding) and interstitial cadence with the **real SDK** on phones and tablets | **FAIL** on API 36 tablet emulator (Google No fill; latest PR run: ad filled but could not be closed) — **accepted by owner (D-67)**, conditional on item 11; PASS on API 26, API 34 and API 34 at tablet size | `ads_real_rewarded`, `ads_real_interstitial`; mock cadence PASS on all 3 |
| 5 | No-fill / offline fallback, no ads during tutorial/puzzle/awakening/launch/Back, every 4 first-time dragons, 180 s / 120 s gates, no banner/app-open | PASS | GUT 273/273 + `cadence_a/b` on 3 emulators + desktop |
| 6 | With-ads AAB from the real `ADMOB_*` variables: owner's IDs in, **no Google test ID anywhere**, test-ID file not packaged | PASS | AAB report, [47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38` |
| 7 | Release fails if a variable is missing/malformed or a test ID | PASS | `tools/test_write_ads_config.sh` 16/16 (CI + local) |
| 8 | targetSdk 36, arm64-v8a + armeabi-v7a, 16 KB pages, not debuggable | PASS | AAB report |
| 9 | Permissions exactly = `tools/permissions_with_ads.txt` (incl. AD_ID); no-ads build = `permissions_no_ads.txt` | PASS | AAB reports |
| 10 | No committed secrets or real AdMob IDs (`check_no_secrets.sh`) | PASS | CI job "Godot import…" and the export job |
| 11 | Owner's Lenovo tablet: consent form, test ads, timer, rating | **PASS** (owner, 2026-12-05) | Lenovo Tab P12 TB370FU, Android 15, Canada; `DEVICE_TEST.md` Part C steps 1–7 all OK (`QA_REPORT.md` "Physical device") |
| 12 | Privacy policy (AdMob, UMP, advertising ID, 13+) live on GitHub Pages | OWNER | `docs/privacy.html` goes live when this PR is merged |
| 13 | Play Console: Ads = Yes, Advertising ID = Yes, Data safety per `docs/store/DATA_SAFETY_ADS.md`, target audience 13+ | OWNER | |
| 14 | Regression: 13 journeys on 3 emulators, desktop E2E, screen matrix | PASS | [47316426792](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/47316426792) on `8915a38` |

## Owner actions before uploading 0.3.0
1. ~~Decide on item 4~~ — done: option (a), D-67.
2. ~~Run `docs/DEVICE_TEST.md` part C~~ — done, all PASS (2026-12-05). Was: run it on the Lenovo tablet with this build's debug APK (test ads) and send the results.
3. Merge the PR so `privacy.html` goes live; complete Play Console items 13.
4. Only then: `release.yml` → ads `with-ads`, version_code `5`.

---

# 0.2.1 checklist (kept for reference)

# Release checklist — Legend Arrow 0.2.1 (versionCode 4)

> **Status (0.2.1): all items PASS or OWNER.** Item 18 (full-storage save) is PASS, so the 0.2.0 production block is lifted. Evidence: [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`.

Final run: [CI 44470278817](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44470278817) on `a0b8717`, all jobs green (also [44464519633](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44464519633) on `8a4b555`).

Statuses:
- **PASS**: executed with assertions (see `QA_REPORT.md`).
- **BLOCKED**: needs the owner's device.
- **OWNER**: a release-time action only the owner can take.

| # | Item | Status | Evidence |
|---|---|---|---|
| 1 | Reproducible builds, pinned dependencies | PASS | Godot 4.7.2 by SHA-256; GUT vendored; Gradle wrapper; GMA 24.4.0 / UMP 3.2.0; bundletool 1.18.1 by SHA-256; rembg 2.0.67 + model by SHA-256; Actions pinned by commit |
| 2 | Package identity, version | PASS | `com.mariaalejandraboada.legendarrow`, versionCode 4, versionName 0.2.1 (APK + both AABs, "versionCode is 4"), [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176` |
| 3 | Target API, ABIs, 16 KB pages | PASS | targetSdk 36; arm64-v8a + armeabi-v7a; 16 KB ELF + zip alignment |
| 4 | No new permissions | PASS | merged-manifest audit against `tools/permissions_allowlist.txt` (v0.1 baseline; replaced by exact-match `tools/permissions_{with,no}_ads.txt` in 0.3.0, D-57) |
| 5 | Test config separate from production | PASS | debug/CI use Google test IDs only; a real release refuses test or missing IDs |
| 6 | No committed secrets | PASS | `check_no_secrets` in CI |
| 7 | Signing-certificate SHA-256 printed for comparison with Play Console | PASS | `aab_report.txt`, run 44464519633 (check fails if missing) |
| 8 | Content: 100 certified puzzles, rising difficulty, English only | PASS | `QA_REPORT.md` 9.1 |
| 9 | All 100 dragons imported (no ART PENDING) | PASS | `docs/ART_STATUS.md`: 100/100 |
| 10 | Save migration from v0.1 (real save) | PASS | fixture test |
| 11 | Emulator E2E on API 26 / 34 / 36 | PASS | 13/13 each (runs 44554390772, 44464519633). The API 26 save mismatch is a test-environment issue (`docs/qa/SAVE_INVESTIGATION.md`) |
| 12 | Screen matrix P1–P7 reviewed | PASS | 20 screens incl. the "Storage full" message, `docs/qa/VISUAL_QA.md`; [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176` |
| 13 | Memory settles; download ≤ 120 MB | PASS | 48.8 MB arm64 (with ads) |
| 14 | Feel and stability on a real device | PASS | owner's Lenovo tablet: all 15 `docs/DEVICE_TEST.md` checklist items PASS (15-minute session without lag, progress kept after force-close). Optional frame-time numbers (Part B): not run |
| 15 | Privacy policy and Data Safety current | PASS (docs) / OWNER (publish) | `docs/privacy.html` updated for 0.2.0; no Data Safety answer changes |
| 16 | Store graphics (English, 20 files) | PASS | CI artifact `play-store-assets` |
| 17 | APK/AAB checksums | PASS | `.sha256` files in CI artifacts |
| 18 | **Save never reports success for a broken write on a full device** | **PASS** (0.2.1) | `scripts/enospc_check.sh` on a real full tmpfs, [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176`: the 0.2.0 path still loses the save (baseline), the 0.2.1 path reports the failure (err 13), keeps the previous save as main, raises the "Storage full" message and saves once space is freed. Fix: D-52 |
| 19 | No device feature required unintentionally; `android.hardware.screen.portrait` not required | PASS | `scripts/check_apk.sh`: required = android.hardware.faketouch only; portrait not required; [push 44932357054](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932357054), [PR 44932382693](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44932382693) on `8004176` (D-53) |
| 20 | Release workflow does not depend on a full Maven Central download (Gradle cache fallback) | PASS | [Release AAB run #4](https://github.com/MariaAlejandraBoadaRodriguez/legend-arrow/actions/runs/44954485830): exact cache key missed, restored via restore-keys from the previous release cache (`gradle-release-43df1ba5…`); signed AAB built, versionCode 4, all checks PASS (D-54) |

## Owner actions before uploading 0.2.1
1. ~~Run `docs/DEVICE_TEST.md` on the Lenovo tablet.~~ Done: all 15 items PASS.
2. Replace the hosted privacy policy page with the new `docs/privacy.html`. No Data Safety changes are needed in Play Console.
3. Upload the new store graphics from the `play-store-assets` artifact (Main store listing → Graphics). Upload them in number order.
4. 0.2.1 may go to production (item 18 PASS). Run `release.yml` with `version_code` = 4.
5. Build the signed AAB with your upload key: `release.yml` (or `scripts/export_release.sh`). Check that the printed certificate SHA-256 matches Play Console → App integrity. Upload to internal testing first.
