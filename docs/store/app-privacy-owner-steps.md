# App Store Connect owner steps for budgetplanner 1.0.3 (copy-ready)

Apple submit attempt run 49669428897 (2026-12-15) was blocked by Apple with:
- STATE_ERROR.APP_DATA_USAGES_REQUIRED: published App Privacy answers needed.
- Compliance form SECURITYASF395E pending.
- Compliance form AIGENERATEFD1DE pending.
Probe run 49670378870 confirmed there is no public ASC API resource for
appDataUsages or appComplianceForms (all 404 PATH_ERROR), so these three
forms can only be completed by the account owner in App Store Connect.
Everything else is ready: build 7 VALID attached, version 1.0.3 MANUAL,
availability 175/175, screenshots 10/10 COMPLETE en/ar x 6.7/6.1/iPad,
header+search placed, 6 products + subscription group already added to the
review submission (READY_FOR_REVIEW). After the forms are done, re-run
asc_submit.yml mode=submit version=1.0.3; only the version item remains.

## App Privacy answers (App Privacy section -> Get Started / Edit)
Privacy policy URL: https://roidnet.com/links/app-privacy.html
Data collection: Yes, data is collected (by Google AdMob ads and RevenueCat
purchases). Nothing is used to track the user across apps or websites.
Declare exactly:
- Identifiers -> Device ID: collected, NOT linked to identity, NOT tracking,
  purposes: Third-Party Advertising, Analytics.
- Usage Data -> Advertising Data: collected, NOT linked, NOT tracking,
  purpose: Third-Party Advertising.
- Usage Data -> Product Interaction: collected, NOT linked, NOT tracking,
  purposes: Third-Party Advertising, Analytics.
- Diagnostics -> Crash Data + Performance Data: collected, NOT linked,
  NOT tracking, purpose: App Functionality / Analytics.
- Purchases -> Purchase History: collected, NOT linked, NOT tracking,
  purpose: App Functionality.
Everything else (contact info, location, health, financial info, contacts,
user content, browsing/search history, sensitive info): NOT collected.
The budget data itself stays on the phone; there is no account.
Then Publish the answers.

## Compliance forms
- Security form (SECURITYASF395E): answer truthfully that the app uses only
  standard HTTPS/TLS, no custom or non-exempt encryption
  (ITSAppUsesNonExemptEncryption = false), no account/passwords stored.
- AI-generated content form (AIGENERATEFD1DE): the app contains no
  AI-generated content shown to users and no generative AI feature; all
  lessons and content are fixed, reviewed text bundled with the app.
