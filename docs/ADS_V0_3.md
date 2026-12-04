# Legend Arrow 0.3.0: real AdMob ads (plan, phase 1)

Status: **phase 1 done; owner answered the open questions on 2026-12-04 (D-58…D-63, section 5).** Phase 2 (wiring, versionCode 5, tests, release rehearsal) starts only after the owner confirms the GitHub variables are set.

Owner decision (D-55): monetize with **AdMob ads only**; no in-app purchases yet. Production today: 0.2.1 / versionCode 4, built `without-ads`.

## 1. Audit: what existed in the code at 0.2.1 (before the owner's answers)

The ads code from v0.1 (M3) is complete but switched off in production: store builds use `release.yml` with `without-ads`, which leaves the plugin and Google SDKs out entirely (D-39).

| Piece | Where | What it does today |
|---|---|---|
| SDKs | `addons/legend_ads/legend_ads_editor.gd` | Google Mobile Ads `play-services-ads:24.4.0`, UMP `user-messaging-platform:3.2.0`, via the in-repo Kotlin plugin (D-27) |
| Audience | `AdConfig.audience` = `"unknown"` (no age screen) | **Everyone** gets the restricted treatment: `TAG_FOR_CHILD_DIRECTED_TREATMENT_TRUE`, `TAG_FOR_UNDER_AGE_OF_CONSENT_TRUE`, `MAX_AD_CONTENT_RATING_G`, enforced again natively in `AdSettings.parse` (D-28) |
| Advertising ID | export plugin | `AD_ID`, `ACCESS_ADSERVICES_AD_ID/ATTRIBUTION/TOPICS` removed from the merged manifest (D-29) |
| Consent | `ConsentService` + plugin `requestConsentUpdate` | One UMP update per launch; form shown only if UMP says it is required; refusal/offline/error = no ads, game unaffected |
| Consent change | Settings → "Privacy options" (`settings.gd::_privacy_options`) | Opens UMP's privacy options form when UMP reports it is required; otherwise opens the in-game privacy page |
| IDs | `AdConfig` | Debug and CI: Google's official test IDs. Release: `ads_release.json` (git-ignored) or ads refuse to start (`release_errors()`: missing, test ID, not `ca-app-pub-`, app id without `~`, UMP not configured) |

### Formats and placements, with their exact rules

| Format | Placement | Exact rules in code | Live? |
|---|---|---|---|
| **Rewarded** ("Watch ad · Get 1 hint") | Puzzle → Hint sheet (`puzzle.gd::open_hint_sheet`) | Offered only after the 3 free hints of that puzzle are used (`Progression.FREE_HINTS_PER_LEVEL = 3`) and only if `rewarded_available()` (plugin present + valid config + UMP `can_request_ads` + not disabled by `RemoteConfig`). The reward is stated before showing. Tap → load (dialog "Loading…" with Keep playing = cancel) → show. Hint granted **only** from the SDK earned-reward callback, once per presentation id, persisted with a receipt; dismiss/failure grants nothing and consumes nothing. Failure → "No ad available. You can keep playing." with Try again disabled for 5 s (no automatic retries). Game audio muted and the speed timer held while full screen (D-45). | No (no-ads builds) |
| **Interstitial** | Results → **Next** (`level_complete.gd::_on_next`), only when no awakening is pending | `InterstitialPolicy`: context must be `between_levels`; ≥ 5 completed non-tutorial levels since the last interstitial; ≥ 180 s since **any** full-screen ad (rewarded included); `RemoteConfig` can only reduce. Never waits for a load (shows only if already loaded). **But** `restricted_audience` is true for everyone, so it is **always blocked** (`"restricted_audience"`). | No, and disabled by design (D-28) |
| Banner | — | Does not exist | — |
| App open | — | Does not exist | — |

Notes from the audit:
- The tutorial screen (`tutorial.gd`), awakening (`awakening.gd`), creature page, bestiary, world/level select and home have **no** ad entry points (only `puzzle.gd`, `level_complete.gd`, `settings.gd` touch `Game.ads`).
- Every first clear unlocks a dragon, so Results → Next goes to the **awakening**, never to the interstitial path. As written, an interstitial could only ever appear on a replay. If interstitials are enabled, the placement must move (proposal below).
- The in-game privacy page says "Ads are optional and only give extra hints." (`PRIVACY_ADS`): that becomes untrue if interstitials are enabled; phase 2 updates it.
- With `TAG_FOR_UNDER_AGE_OF_CONSENT_TRUE`, UMP is expected **not** to show the GDPR form (status "not required"; ads are limited/non-personalised). Then Settings → Privacy options falls back to the privacy page. To be confirmed on the emulator in phase 2 (Google's docs pages are blocked by this environment's network, so not checked here). **Superseded:** the owner chose 13+ without TFUA (D-58), so the GDPR form is expected to appear in the EEA.

## 2. Final placements (owner-approved 2026-12-04)

| Rule | Final |
|---|---|
| Audience | **13+ only** (Play Console target audience 13+; owner re-confirms). No child-directed (TFCD) or under-age-of-consent (TFUA) tags. Personalised ads only where UMP consent allows; non-personalised otherwise. Max ad content rating **PG** (D-60). |
| Formats | **Rewarded hint** + **one interstitial slot**. No banners, no app-open ads, no rewarded interstitials, no ads on Home, Settings, Bestiary or level select. |
| Never | In the tutorial (first run or replay); during a puzzle (an ad only starts from the player's own tap on "Watch ad" in the hint sheet, which pauses the timer); during or right after an awakening; on app launch/resume; on Back; after a failure. |
| Rewarded | **Unchanged from 0.2.1 code** (D-63): always optional, offered only after the 3 free hints, reward stated before, granted once from the SDK callback, "No ad available. You can keep playing." on failure. (The earlier proposal "not on world 1's first 3 puzzles" is dropped.) |
| Interstitial cadence (D-63) | **After every 4 first-time dragon completions.** The counter counts only a dragon's **first** completion (replays, restarts and the tutorial never count). The first interstitial becomes due after the **4th dragon of world 1**, the next after the 8th, and so on. The counter is saved, so quitting the app does not reset it. When an interstitial is shown, the counter goes back to 0. |
| Interstitial slot | The **natural transition after a completion**: leaving the dragon's awakening/page (Continue or Back from `creature_detail` reached from a non-replay awakening), or Results → Next when no awakening is pending. The board is not shown yet, so the speed timer (starts on the first tap) is unaffected. |
| Interstitial gates (D-63) | Due (counter ≥ 4) **and** already loaded **and** ≥ **180 s** since any full-screen ad, rewarded included **and** ≥ **120 s** since app launch. If a gate fails at a slot, nothing is shown and the ad stays due for the next slot (the counter keeps counting; it never shows more than one per slot). **No per-session cap.** Never delays navigation. |
| Consent | UMP at launch. **EEA/UK (GDPR message): the form must appear**; accept or decline, the game stays playable. **Settings → Privacy options reopens the form** (and the US state opt-out). Non-EEA: no form. |

## 3. AdMob: what to set up

### 3a. Ad units (AdMob → Apps → Legend Arrow → Ad units → Add ad unit)

| # | Format | Name | Settings |
|---|---|---|---|
| 1 | **Rewarded** | `LA_Android_Rewarded_Hint` | Reward amount `1`, reward item `hint`. Server-side verification: off. |
| 2 | **Interstitial** | `LA_Android_Interstitial_BetweenPuzzles` | Image and video allowed. No AdMob frequency cap needed (the game caps itself). |

No banner, app-open or native units.

### 3b. Privacy & messaging → European regulations (GDPR)
1. AdMob → **Privacy & messaging** → **European regulations** → **Create message**.
2. **Apps**: select **Legend Arrow** (Android). **Languages**: English.
3. **User consent options**: choose **Consent, Do not consent, or Manage options** (so declining is one tap). **Close (do not consent)**: off.
4. **Targeting**: **Countries subject to GDPR (EEA and UK)**; also tick **Switzerland** if offered.
5. **Privacy policy URL**: the public URL of `docs/privacy.html` (0.3.0 version) on `mariaalejandraboadarodriguez.github.io`.
6. Leave the default **purposes** and **ad partners** (Google's commonly used set).
7. **Styling**: keep the default (light) or match the game's ivory; no other text is needed.
8. **Publish**. Status must read **Published**.

### 3c. Privacy & messaging → US state regulations
1. AdMob → **Privacy & messaging** → **US state regulations** → **Create message**.
2. **Apps**: **Legend Arrow**. **Languages**: English.
3. Message type: the **opt-out** message ("Do not sell or share my personal information"). It is not shown at launch; the game opens it through **Settings → Privacy options** (UMP's privacy options entry point).
4. **Targeting**: all **regulated US states** (the default list).
5. **Privacy policy URL**: same as GDPR.
6. **Publish**. Status must read **Published**.

Only then set `ADMOB_CONSENT_MESSAGES_PUBLISHED` = `true` (section 4).

### 3d. Blocking controls (AdMob → Blocking controls → Legend Arrow, or "All apps")
- **Content → Maximum ad content rating: PG** (D-60). G is the safer, lower-fill option; T and MA are too strong for a calm 13+ dragon game. The app also sends PG on every request.
- **Sensitive categories** (Content → Sensitive categories): **block** Dating, Sexual & reproductive health, References to sex & sexuality, Sensational & shocking, Get rich quick, Gambling & betting (if offered), Consumer loans, Weight loss, Cosmetic procedures & body modification, Black magic, astrology & esoteric, Politics, Religion. Leave the rest allowed (blocking more lowers fill). AdMob's category names change over time: block the closest match it shows.

## 4. GitHub Actions repository variables

GitHub → repository → **Settings → Secrets and variables → Actions → Variables tab → New repository variable**. Paste the values exactly as AdMob shows them (no quotes, no spaces):

| Variable name | Value | Format checked by the build |
|---|---|---|
| `ADMOB_APP_ID` | AdMob **App ID** | `ca-app-pub-1886828914694492~<digits>` |
| `ADMOB_REWARDED_HINT_UNIT_ID` | unit 1 ID | `ca-app-pub-1886828914694492/<digits>` |
| `ADMOB_INTERSTITIAL_UNIT_ID` | unit 2 ID | `ca-app-pub-1886828914694492/<digits>` |
| `ADMOB_CONSENT_MESSAGES_PUBLISHED` | `true` once the GDPR + US state messages are **published** | exactly `true` |

Why variables and not secrets: AdMob IDs are not credentials (they end up in every installed APK), but they must not live in git. They are only read by `release.yml`. The old `ADS_RELEASE_JSON` secret becomes unused in phase 2 and can be deleted afterwards.

Rules phase 2 enforces (all already decided here):
- **Real IDs are never committed.** `release.yml` writes `ads_release.json` into the runner workspace from the variables, uses it once and deletes it; `check_no_secrets.sh` fails if that file (or any `ca-app-pub-1886828914694492` string) is ever tracked.
- **Debug and CI builds always use Google's official test IDs** (`AdConfig.TEST_*`, debug export puts the test app id in the manifest; `check_apk.sh` asserts it). CI never sees the variables.
- **A with-ads release fails** (before export) if any of the four variables is missing or malformed, if any value contains Google's test publisher `ca-app-pub-3940256099942544`, or if the publisher in any ID is not `pub-1886828914694492`; and (after export) if the AAB's manifest or packaged files contain a test ID.

## 5. Owner answers (2026-12-04)

| # | Question | Answer | Decision |
|---|---|---|---|
| 1 | Audience / AD_ID | **13+ only**; remove TFCD/TFUA; keep the "never during puzzle, tutorial, awakening, launch/resume, Back" rules; **AD_ID included** in the with-ads build | D-58, D-59 |
| 2 | Content rating | Owner leans PG; recommended **PG** | D-60 |
| 3 | Interstitials | **Enabled** with the caps in section 2, **max 2 per session** | D-61 (superseded) |
| 3b | Interstitial cadence (2nd answer) | **Every 4 first-time dragon completions**, first after world 1's 4th dragon; no session cap; 180 s gap; 120 s after launch; only if loaded; replays don't count; rewarded unchanged; no banner, no app-open | **D-63** |
| 4 | Consent tests | EEA (debug geography): form **must** appear; game playable after accept and after decline; Settings → Privacy options reopens it. Non-EEA: no form. US state message tested too | D-62 |

Done now (2026-12-04): `AD_ID` is no longer stripped by `addons/legend_ads` (Privacy Sandbox permissions still are); `tools/permissions_with_ads.txt` includes it; `check_apk.sh` / `export_release.sh` require AD_ID in ads builds and forbid it in no-ads builds. Privacy page and `docs/store/DATA_SAFETY_ADS.md` rewritten for 13+.

Phase 2 code (not done yet): `AdConfig` audience `adult` (no TFCD/TFUA, rating PG), `AdSettings.parse` (Kotlin) no longer forces child flags, `InterstitialPolicy` cadence + gates above (D-63) + saved first-completion counter + new slot, UMP debug geography (EEA / regulated US state / other) in debug builds for the E2E tests, `PRIVACY_ADS` string, release variables and versionCode 5.

## 6. Phase 2 test list (agreed; nothing run yet)

All with Google **test** IDs only; unit/integration tests (GUT, mock provider) plus emulator E2E on phone and tablet profiles. Every row must execute with assertions; none may be skipped or retried to go green.

| # | Area | Test |
|---|---|---|
| T1 | Consent, EEA | UMP debug geography EEA, fresh install: GDPR form **appears**; accept → ads allowed, game playable; decline → game playable (ads limited or none) |
| T2 | Consent, change | Settings → Privacy options reopens the form; changing the choice updates `can_request_ads` without restarting |
| T3 | Consent, non-EEA | Debug geography "other": no form, ads allowed, game playable |
| T4 | Consent, US states | Debug geography regulated US state: no form at launch; Settings → Privacy options opens the US opt-out |
| T5 | Rewarded | Hint granted **exactly once** per watched ad (duplicate/late callbacks harmless); closed early = no hint, no free hint consumed |
| T6 | No fill / offline | Rewarded and interstitial: "No ad available. You can keep playing.", no retry loop, game fully playable offline |
| T7 | Lifecycle | Ad closed early; app backgrounded and resumed during an ad: state restored, no double grant, no crash |
| T8 | Timer | Speed timer paused during any full-screen ad; time after the ad equals time before |
| T9 | Never | No ad during the tutorial (first run + replay), during a puzzle, during an awakening, on launch/resume, on Back |
| T10 | Cadence every 4 | First-time completions 1–3 → **no** interstitial; 4th dragon (world 1) → interstitial at the transition after its awakening/page; counter resets; 8th → next one |
| T11 | Replays don't count | Replaying completed dragons (any number) never advances the counter or triggers an interstitial |
| T12 | 180 s gap | Due interstitial is **not** shown if < 180 s since any full-screen ad (rewarded included); shown at the next slot once ≥ 180 s |
| T13 | 120 s after launch | Due interstitial is not shown within 120 s of launch; shown at the next slot after that |
| T14 | Only if loaded | Not loaded at the slot → navigation continues immediately, ad stays due |
| T15 | Persistence | Counter survives kill/relaunch (e.g. 3 dragons, relaunch, 4th dragon → interstitial) |
| T16 | No other formats | No banner, no app-open ad anywhere (provider never asked to load them) |
| T17 | Release rehearsal | with-ads AAB: no test IDs, versionCode 5, targetSdk, 64-bit + 16 KB, not debuggable, exact permissions incl. AD_ID, `check_no_secrets.sh` |
