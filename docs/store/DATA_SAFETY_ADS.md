# Play Console answers for the with-ads build (0.3.0 / versionCode 5)

Fill these in **before** you send versionCode 5 for review. The live 0.2.1 build has no SDKs; once these answers are submitted, the store listing shows "Contains ads" and the new Data safety section.

Basis (owner decisions D-58…D-61, 2026-12-04): audience **13+ only**; Google Mobile Ads SDK 24.4.0 + UMP SDK 3.2.0; **no** child-directed / under-age tags; personalised ads where UMP consent allows; max rating PG; merged manifest = `tools/permissions_with_ads.txt` (includes `com.google.android.gms.permission.AD_ID`).

> **Check before you submit.** Google's own disclosure pages could not be opened from the build environment (network policy). Open them and compare row by row; if Google lists more than below, declare more (declaring too much is allowed, declaring too little is a policy violation):
> - Google Mobile Ads SDK: <https://developers.google.com/admob/android/privacy/play-data-disclosure>
> - UMP SDK: the "Data disclosure" page linked from <https://developers.google.com/admob/android/privacy>

Fill the screens in this order (App content page, top to bottom, then Data safety).

---

## A. App content → Target audience and content
1. **Target age groups**: tick **13–15, 16–17, 18 and over** only. Leave every group under 13 unticked. → Next.
2. **Appeal to children** ("Could your store listing unintentionally appeal to children?"): answer honestly. The listing shows realistic dragons, no cartoon style, and no child-directed wording. If Play asks, answer **No**. If Google later decides it does appeal to children, they will ask you to change the listing or the audience.
3. Save. (No Families screens appear when no group under 13 is ticked.)

## B. App content → Ads
1. **Does your app contain ads?** → **Yes, my app contains ads**.
2. Save.

## C. App content → Advertising ID
1. **Does your app use advertising ID?** → **Yes**.
2. **Why does your app need to use advertising ID?** tick: **Advertising or marketing**, **Analytics**, **Fraud prevention, security, and compliance**.
3. Save. (Matches the manifest: the with-ads build declares `AD_ID`; `export_release.sh` fails the build if it does not.)

## D. App content → Data safety

### Screen 1: Overview
Read → **Next**.

### Screen 2: Data collection and security
| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (the Google SDKs use HTTPS/TLS) |
| Which of the following methods of account creation does your app support? | **My app does not allow users to create an account** |
| Do you provide a way for users to request that their data is deleted? (if asked) | **No** (the developer stores no user data; Google's data is handled under Google's policy; users can reset or delete their advertising ID in Android settings) |
| Independent security review (if asked) | **No** |

**Next.**

### Screen 3: Data types
Tick exactly these, nothing else:

| Category | Data type | Source |
|---|---|---|
| Location | **Approximate location** | Google Mobile Ads (derived from IP address) |
| App activity | **App interactions** | Google Mobile Ads (app launches, ad views and taps) |
| App info and performance | **Crash logs** | Google Mobile Ads |
| App info and performance | **Diagnostics** | Google Mobile Ads (SDK performance) |
| Device or other IDs | **Device or other IDs** | Google Mobile Ads (**Android advertising ID**, app set ID), UMP (consent record identifiers) |

Leave **unticked**: Personal info, Financial info, Health and fitness, Messages, Photos and videos, Audio, Files and docs, Calendar, Contacts, Precise location, Web browsing, In-app search history, Installed apps, Other user-generated content, Other actions, Other app performance data. (Game progress and best times never leave the device, so they are not "collected" under Play's definition.)

**Next.**

### Screen 4: Data usage and handling (one form per ticked type)
Use these answers for each of the five data types, with the exceptions below:

| Question | Answer |
|---|---|
| Is this data collected, shared, or both? | **Collected** and **Shared** (tick both: it is sent to Google and its ad partners for advertising) |
| Is this data processed ephemerally? | **No** |
| Is this data required for your app, or can users choose whether it's collected? | **Data collection is required (users can't turn off this data collection)**. Consent limits personalisation in some regions, but there is no in-game switch that stops all ad data collection. |
| Why is this user data collected? | **Advertising or marketing**; **Analytics**; **Fraud prevention, security, and compliance** |
| Why is this user data shared? | **Advertising or marketing**; **Fraud prevention, security, and compliance** |

Exceptions:
- **Device or other IDs**: under "collected" also tick **App functionality** (UMP stores the consent choice so it is not asked every launch); under "shared" also tick **Analytics**.
- **Crash logs** and **Diagnostics**: under "collected" tick **Analytics** and **Fraud prevention, security, and compliance** (not Advertising); under "shared" tick **Fraud prevention, security, and compliance** (add **Analytics** if Google's page lists it).

**Next.**

### Screen 5: Preview
Check the preview says the app may share and collect: Location, App activity, App info and performance, Device or other IDs; "Data is encrypted in transit"; "You can't request that data be deleted". **Save**, then send it with the release.

## E. Other places to update

| Where | What |
|---|---|
| Store presence → Store settings → **Privacy policy** | Public URL of the 0.3.0 `docs/privacy.html` on `mariaalejandraboadarodriguez.github.io`. Publish the new page **before** sending versionCode 5 for review (the same URL goes in both AdMob consent messages). |
| App content → **Content rating** | Ads do not change the IARC questionnaire; redo it only if Play asks. |
| Main store listing → description | Optional: "Optional ads; the whole game can be finished without watching any." Avoid child-directed wording (13+ audience). |
| AdMob | Ad units, GDPR + US state messages, Blocking controls: `docs/ADS_V0_3.md` §3. `app-ads.txt` is already live at `https://mariaalejandraboadarodriguez.github.io/app-ads.txt`. |
