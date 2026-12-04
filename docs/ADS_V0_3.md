# Legend Arrow 0.3.0: real AdMob ads (plan, phase 1)

Status: **phase 1 (audit + proposal + docs) done, waiting for the owner.** Phase 2 (wiring, versionCode 5, tests, release rehearsal) starts only after the owner confirms the GitHub variables are set and answers the open decisions in section 5.

Owner decision (D-55): monetize with **AdMob ads only**; no in-app purchases yet. Production today: 0.2.1 / versionCode 4, built `without-ads`.

## 1. Audit: what exists in the code today (0.2.1)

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
- With `TAG_FOR_UNDER_AGE_OF_CONSENT_TRUE`, UMP is expected **not** to show the GDPR form (status "not required"; ads are limited/non-personalised). Then Settings → Privacy options falls back to the privacy page. To be confirmed on the emulator in phase 2 (Google's docs pages are blocked by this environment's network, so not checked here).

## 2. Proposed final placements (calm UX)

| Rule | Proposal |
|---|---|
| Formats | **Rewarded hint** + **one interstitial slot**. No banners, no app-open ads, no rewarded interstitials, no ads on Home, Settings, Bestiary or level select. |
| Never | In the tutorial (first run or replay); during a puzzle (an ad is only ever started by the player's own tap on "Watch ad" in the hint sheet, which already pauses the timer); during or right after an awakening; on app launch/resume; on Back; after a failure. |
| Rewarded | Unchanged: always optional, offered only after the 3 free hints, reward stated before, granted once from the SDK callback, "No ad available. You can keep playing." on failure. Also **not offered on world 1's first 3 puzzles** (players learn the free hints first). |
| Interstitial slot | **Leaving a dragon's page after its fresh awakening** (Continue/Back from `creature_detail` reached from a non-replay awakening) **and** Results → Next when no awakening is pending. Both are "between puzzles": the board is not shown yet, so the speed timer (which starts on the first tap) is unaffected. Shown only if already loaded; never delays navigation. |
| Interstitial eligibility | Not before **world 1 is complete** (all 10 world-1 puzzles; tutorial never counts). Then: ≥ **5** completed puzzles since the last interstitial; ≥ **300 s** since any full-screen ad, rewarded included (hard floor stays 180 s in `RemoteConfig`); ≥ **120 s** after app start; at most **3 per app session**; never the same transition as a rewarded ad. Must be skippable per Google's format (we do not control the close timer). |
| Audience | Keep the child-directed / under-age / G treatment for everyone (no age screen). This keeps the Families-safe setup. Enabling interstitials for this audience **replaces D-28's "no interstitials"** and needs your confirmation (section 5, question 1). |

## 3. AdMob: ad units to create

AdMob → Apps → Legend Arrow → **Ad units → Add ad unit**:

| # | Format | Suggested name | Settings |
|---|---|---|---|
| 1 | **Rewarded** | `LA_Android_Rewarded_Hint` | Reward amount `1`, reward item `hint`. Leave "server-side verification" off. |
| 2 | **Interstitial** | `LA_Android_Interstitial_BetweenPuzzles` | Ad types: image and video are fine; frequency capping in AdMob optional (the game caps itself). |

No banner, app-open or native units. Also in AdMob (no code needed):
- **Privacy & messaging → GDPR**: create and **publish** a European regulations message for Legend Arrow (Google certified CMP). Also publish the **US state regulations** message. The game reads both through UMP.
- **Blocking controls → Content → Maximum ad content rating: G** (the app already requests G; this is a second lock).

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

## 5. Open decisions for the owner (answer before phase 2)

1. **Interstitials for a child-directed audience.** Today D-28 disables them for everyone. Proposal: enable them with the caps above, child-directed + G. Yes / no?
2. **Advertising ID.** Your note says "AD_ID expected" in the with-ads manifest. With the current (recommended) setup it is **not**: every request is child-directed, so the advertising ID must not be collected and the permission is removed (D-29); the CI with-ads build confirms the manifest has no AD_ID. Keeping AD_ID would require declaring the app **13+ only** in Play Console → Target audience (no children's age groups), giving the adult treatment (personalised ads with UMP consent), and accepting the risk that Google judges a dragon puzzle game as "appealing to children" anyway. **Which age groups are ticked in Play Console → App content → Target audience today?** Recommendation: keep children in the audience and keep AD_ID removed. The permissions audit, privacy page and Data Safety answers in this commit follow that recommendation; if you choose 13+, they change in phase 2.
3. **EEA consent test expectation.** With the child-directed/under-age tags, UMP is expected to show **no** consent form even in the EEA. Phase 2's "consent flow EEA" test will then assert "no form, ads limited, game playable, Settings → Privacy options opens the privacy page". OK?
