# Play Console answers for the with-ads build (0.3.0 / versionCode 5)

Fill these in **before** you send versionCode 5 for review. The live 0.2.1 build has no SDKs; once these answers are submitted, the store listing shows "Contains ads" and the new Data safety section.

Basis: the merged manifest and SDKs of the with-ads build (`tools/permissions_with_ads.txt`, `docs/DATA_SAFETY.md`): Google Mobile Ads SDK 24.4.0 and UMP SDK 3.2.0; every ad request child-directed + under-age-of-consent + rating G; `AD_ID` permission removed. These answers follow the recommended audience setup in `docs/ADS_V0_3.md` §5 (children stay in the target audience, no advertising ID). **If you choose 13+ only with AD_ID, the starred (\*) answers change.**

> **Check before you submit.** Google's own disclosure pages could not be opened from the build environment (network policy). Open them and compare row by row; if Google lists more than below, declare more (declaring too much is allowed, declaring too little is a policy violation):
> - Google Mobile Ads SDK: <https://developers.google.com/admob/android/privacy/play-data-disclosure>
> - UMP SDK: the "Data disclosure" page linked from <https://developers.google.com/admob/android/privacy>

---

## A. App content → Ads

1. **Does your app contain ads?** → **Yes, my app contains ads**.
2. Save.

## B. App content → Advertising ID \*

1. **Does your app use advertising ID?** → **No**.
   Why: the with-ads manifest has no `com.google.android.gms.permission.AD_ID` (removed on purpose, checked by `export_release.sh` on every build). Play checks this answer against the manifest of each upload targeting API 33+; they match.
2. Save.

## C. App content → Target audience and content

Keep your current age groups (see `docs/ADS_V0_3.md` §5, question 2). If any age group **under 13** is ticked, the next screens appear:
1. **Ads and monetization / "Does your app show ads to children?"** → **Yes**.
2. **Ads SDKs**: confirm you use only **Families self-certified ads SDKs** → Google Mobile Ads (AdMob) is on Google's self-certified list. Answer **Yes**.
3. Families policy commitment: **accept**.
4. **Appeals to children** (only if you ticked 13+ age groups only, which is not the recommendation): answer honestly; dragons + simple puzzles may be judged as appealing to children.

## D. App content → Data safety

### Screen 1: Overview
Read → **Next**.

### Screen 2: Data collection and security
| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (the Google SDKs use HTTPS/TLS) |
| Which of the following methods of account creation does your app support? | **My app does not allow users to create an account** |
| Do you provide a way for users to request that their data is deleted? (if asked) | **No** (the developer stores no user data; Google's data is under Google's policy) |
| Has your app's data handling been independently validated / security review? (if asked) | **No** |
| Families policy commitment (only shown if the target audience includes children) | **Yes** |

**Next.**

### Screen 3: Data types
Tick exactly these, nothing else:

| Category | Data type | Source |
|---|---|---|
| Location | **Approximate location** | Google Mobile Ads (derived from IP address) |
| App activity | **App interactions** | Google Mobile Ads (app launches, ad views and taps) |
| App info and performance | **Crash logs** | Google Mobile Ads |
| App info and performance | **Diagnostics** | Google Mobile Ads (SDK performance) |
| Device or other IDs | **Device or other IDs** \* | Google Mobile Ads (app set ID; not the advertising ID), UMP (consent record identifiers) |

Leave **unticked**: Personal info, Financial info, Health and fitness, Messages, Photos and videos, Audio, Files and docs, Calendar, Contacts, Precise location, Web browsing, In-app search history, Installed apps, Other user-generated content, Other actions, Other app performance data. (Game progress and best times never leave the device, so they are not "collected" under Play's definition.)

**Next.**

### Screen 4: Data usage and handling (one form per ticked type)
Use the same answers for each of the five data types unless the row below says otherwise:

| Question | Answer |
|---|---|
| Is this data collected, shared, or both? | **Collected** and **Shared** (tick both: it is sent to Google for advertising) |
| Is this data processed ephemerally? | **No** |
| Is this data required for your app, or can users choose whether it's collected? | **Data collection is required (users can't turn off this data collection)**. Ads collect it whenever an ad request is made; consent can limit it in some regions, but there is no in-game off switch. |
| Why is this user data collected? | **Advertising or marketing**; **Analytics**; **Fraud prevention, security, and compliance** |
| Why is this user data shared? | **Advertising or marketing**; **Fraud prevention, security, and compliance** |

Exceptions:
- **Device or other IDs**: also tick **App functionality** under "collected" (UMP stores the consent choice so it is not asked every launch).
- **Crash logs** and **Diagnostics**: under "collected" tick **Analytics** and **Fraud prevention, security, and compliance** (not Advertising); under "shared" tick **Fraud prevention, security, and compliance** (add **Analytics** if Google's page lists it).

**Next.**

### Screen 5: Preview
Check the preview reads: "This app may share these data types with third parties: Location, App activity, App info and performance, Device or other IDs" and "This app may collect these data types: (same)", "Data is encrypted in transit", "You can't request that data be deleted". **Save**, then **Submit** with the release.

## E. Store settings / other places to update

| Where | What |
|---|---|
| Store presence → Store settings → **Privacy policy** | `https://mariaalejandraboadarodriguez.github.io/` page hosting `docs/privacy.html` (0.3.0 version). Publish the new page **before** sending versionCode 5 for review. |
| App content → **Content rating** | Not affected by ads in IARC; only redo if Play asks. |
| Main store listing → description | Optional: "Optional ads; the whole game can be finished without watching any." |
| AdMob → app | Stays linked to the Play listing; `app-ads.txt` is already live at `https://mariaalejandraboadarodriguez.github.io/app-ads.txt`. |

## If you choose "13+ only + advertising ID" instead (\*)
- B: **Yes**, purposes **Advertising or marketing**, **Analytics**, **Fraud prevention**; the build must then declare `AD_ID` (permission list and code change in phase 2).
- D, Device or other IDs: note "Android advertising ID" is included.
- C: no Families screens; answer "Appeals to children" honestly.
- Privacy page: the "Advertising ID" and "Children" sections must be rewritten.
