# Store record: Budget Planner

Written 14 Dec 2026. This is the answer sheet for Play Console and App Store Connect. Nothing here is uploaded automatically, and the listing copy is in `fastlane/metadata/`.

## Category

- Google Play: **Finance**
- App Store: **Finance** (primary). No secondary category.

## Links the listing carries

- Privacy policy URL: https://roidnet.com/links/app-privacy.html
- Terms of use URL: https://roidnet.com/links/app-terms.html
- Standard RoidNet links (Muhammad, 2026-12-15): the same privacy/terms URLs used across the fleet, labelled in every store description as Privacy Policy and Terms of Use (EULA).
- Support: info@roidnet.com, https://roidnet.com/ ; Play contact phone +905510185488.
- Apple: Finance primary category, Education secondary; copyright `2026 RoidNet`; release type MANUAL; promotional text 167/170 chars in en-US and ar-SA.
- App Privacy (Apple) and Data Safety (Play) have no public API to fill or verify; the ready-to-copy answers are the Data safety / App Privacy section below. Everything else is applied and read back via API/CI (asc_store.yml, play_store.yml).

## Ads and purchases

- Contains ads: **yes**. The app id and banner unit are in `lib/core/ads/ad_config.dart`, and the SDK starts on launch behind Google's UMP consent form.
- In-app purchases: **no**. No billing code in this app.
- Every answer below about the advertising identifier is the ads-on set. This app has no ads-off state.

## Google Play content rating (IARC questionnaire)

Every content question is "No". The app ships no user-generated content, no user-to-user interaction, no third-party web browsing, no violence, no sexual content, no profanity, no drugs and no gambling.

| Question | Answer |
| --- | --- |
| Violence (cartoon, realistic, blood) | No |
| Sexuality, nudity, suggestive content | No |
| Profanity or crude humour | No |
| Controlled substances (drugs, alcohol, tobacco) | No |
| Gambling (real or simulated) | No |
| User-generated content, or users interacting | No |
| Shares the user's location | No |
| Shares personal information | No |
| Digital purchases | No |
| Contains ads | Yes |

## App Store age rating

The app rates **4+**.

| Question | Answer |
| --- | --- |
| Cartoon or fantasy violence | None |
| Realistic violence | None |
| Prolonged graphic or sadistic realistic violence | None |
| Profanity or crude humour | None |
| Mature or suggestive themes | None |
| Horror or fear themes | None |
| Medical or treatment information | None |
| Alcohol, tobacco or drug use | None |
| Simulated gambling | None |
| Sexual content or nudity | None |
| Graphic sexual content and nudity | None |
| Gambling and contests | None |
| Unrestricted web access | None |
| User-generated content | None |

## Data safety (Play) and App Privacy (Apple)

In short:

- Advertising ID: collected **yes**, shared **yes** with Google (AdMob), purpose advertising or marketing, optional yes where consent is required (the app runs Google's UMP consent form before the SDK starts).
- Everything else: not collected. No location, personal info, messages, photos or videos, audio, files, calendar, contacts, health, web browsing, app activity, crash logs or in-app search history.
- Data is encrypted in transit: **yes**.
- Users can request deletion: **yes**, by writing to info@roidnet.com; the app's own data can be cleared on the device.

Apple's App Privacy, same state:

- Identifiers > Device ID: collected, used for **third-party advertising**.
- **Tracking: no.** No app in this fleet asks for tracking permission: `NSUserTrackingUsageDescription` may still sit in `Info.plist`, but nothing requests authorisation, so the advertising identifier is never used for tracking across apps. If a request is added later, this answer changes to yes.

## What this document does not prove

It is a reading of the source, the manifests and the app's own data on 14 Dec 2026. No network capture has been made on a device, and the Data safety form itself is filled by hand.
