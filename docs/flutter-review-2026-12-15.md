# flutter-review audit — budgetplanner, 2026-12-15 (v1.0.0+1 -> +2)

Read-only audit first (RoidNet flutter-review checklists), then fixes in
the same change at Muhammad's order. Severity / category / file / issue.

## Fixed in this change
- CRITICAL / IAP / lib/features/learn_tab.dart — no billing at all: all 12
  lessons free, no paywall, no entitlement. Now 4/12 free (35% per
  section, cap 100), lessons 5-12 locked at every entry point, rewarded
  unlock per lesson, RevenueCat `pro` fail-closed (`gating => !pro`,
  cached entitlement honoured, missing SDK key keeps paid locked and
  free open), paywall once after onboarding, never during it, never to
  subscribers, dismissible, Restore Purchases, prices only from store.
- CRITICAL / Code Quality / android — release had no R8 minification or
  resource shrinking and no proguard-rules.pro. Enabled with keep rules
  for Flutter, Ads/UMP, WorkManager (incl. WorkDatabase_Impl, the
  securityplusprep crash), RevenueCat and Play Billing. Proven on a
  release emulator, not only by compiling.
- WARNING / Settings / lib/core/config/app_config.dart — privacy/terms
  pointed at the dashboard legal pages and the contact phone was not
  Muhammad's store number. Now roidnet.com/links/app-privacy.html,
  app-terms.html and +905510185488 in code, paywall, settings, listings
  and descriptions (labelled Terms of Use (EULA) footer, every locale).
- WARNING / Code Quality / lib/core/store.dart — one corrupt JSON record
  crashed the app on open; paid-bill key was year-month, colliding for
  two four-weekly periods in one month. Safe per-record decode; full
  date key with legacy read.
- WARNING / Code Quality / lib/core/budget_math.dart — grouped money the
  app itself writes (1,500.00) did not parse back, so amounts >= 1,000
  were uneditable in English; money(-50) printed 0.50. Both fixed+tested.
- WARNING / Localization / period_tab.dart — payday field rejected
  Arabic-Indic digits silently and did not sync the monthly schedule;
  delete dialogs confirmed with a "Save" button; period range labelled
  the exclusive end date. All fixed.
- WARNING / iOS / ios/Runner/Info.plist — no SKAdNetwork items, no
  ITSAppUsesNonExemptEncryption. Added (49 ids from the RoidNet list,
  encryption false). MinimumOS 15.0 already correct; no ATT prompt and
  non-personalised ads, so no tracking description is needed.
- INFO / Code Quality — duplicate AppConfig classes merged into
  lib/core/config/app_config.dart; dead lib/features/common.dart removed;
  README said ten lessons, the app ships twelve.

## Open, with evidence (not invented around)
- WARNING / Ads / lib/core/ads/ad_config.dart — only real banner unit
  ids exist in the repo (Android/iOS app ids + banner). Rewarded,
  interstitial and app-open unit ids are absent, so rewarded unlocks
  report unavailable and stay locked; no test ids were added. Needs the
  real ids from the app's AdMob record (separate live check).
- WARNING / IAP — RevenueCat SDK keys and store products are not in this
  repo; keys inject via --dart-define from CI secrets once the project
  and products exist. Until then the paywall honestly shows plans
  unavailable and charges nothing.
- INFO / Localization+Architecture — strings live in a parity-checked
  EN/AR table (142+ keys, l10n gate in CI) rather than ARB/gen_l10n, and
  state/routing are plain StatefulWidget/Navigator rather than
  Riverpod/GoRouter. Rewriting both was judged higher risk than value
  for this pass; recorded here instead of silently claimed.
- INFO / Store assets — repo holds 4 designed screenshots per locale
  (Apple 1320x2868 + 1179x2556, Play 1080x1920), feature graphics and
  header/search assets; the 10-per-locale Apple / 8-per-language Play
  sets are not complete in-repo. Store worker owns placement.

## Verdict
NEEDS FIXES -> fixed above; READY for Muhammad's APK test. Not ready to
submit until rewarded ids, RevenueCat keys/products and the full image
sets land. Nothing was uploaded or sent for review.
