# Budget Planner: listing copy, and where every field lives

Written 14 Dec 2026. The copy itself lives in `fastlane/metadata/`, one file per field, and that is the only copy in this repo. This sheet maps each field to its file and records the console answers. If a value here disagrees with a file under `fastlane/metadata/`, the file is right and this sheet is stale.

Default language on both stores: English (United States). Arabic is an additional language with a full listing of its own, not a translation stub.

## Google Play

| Field | Value | Characters |
| --- | --- | --- |
| App name, en-US (limit 30) | `Budget Planner` | 14 / 30 |
| Short description, en-US (limit 80) | `Budget Planner: split monthly pay, track spending and check bills by payday.` | 76 / 80 |
| Full description, en-US (limit 4,000) | `fastlane/metadata/android/en-US/full_description.txt` | 3698 / 4,000 |
| App name, ar (limit 30) | `مخطط الميزانية` | 14 / 30 |
| Short description, ar (limit 80) | `مخطط الميزانية: قسّم دخلك وتابع المصروفات والفواتير حتى موعد الراتب.` | 68 / 80 |
| Full description, ar (limit 4,000) | `fastlane/metadata/android/ar/full_description.txt` | 2861 / 4,000 |
| Category | Finance |  |
| Contains ads | yes. Every ad answer on both stores is the ads-on set (see `docs/store/store-forms.md`) |  |
| In-app purchases | **yes**. RevenueCat (`purchases_flutter`), entitlement `pro`, products `budgetplanner_weekly/monthly/yearly/lifetime`; SDK keys injected at build time, gate fail-closed until configured. |  |
| Privacy policy | https://roidnet.com/links/app-privacy.html |  |
| Terms of use | https://roidnet.com/links/app-terms.html |  |
| Support email | info@roidnet.com |  |

## App Store

| Field | en-US | ar-SA |
| --- | --- | --- |
| Name | `50/30/20 Budget Planner` (23 / 30) | `مخطط الميزانية 50/30/20` (23 / 30) |
| Subtitle | `50/30/20 budget split` (21 / 30) | `حاجات ورغبات وادخار` (19 / 30) |
| Keywords | `income,savings,money,monthly,finance,needs,wants,calculator,percentage,paycheck,salary` (86 / 100 bytes) | `دخل,مصروف,مال,نسبة,راتب,حاسبة,تقسيم,شهري` (73 / 100 bytes) |
| Description | `description.txt` (722 / 4,000) | `description.txt` (646 / 4,000) |

| App Store record | Value |
| --- | --- |
| Category | Finance |
| Age rating | 4+ |
| Privacy policy URL | https://roidnet.com/links/app-privacy.html |
| Support URL | https://roidnet.com/ |
| Default language | English (United States) |

## Contact in the listing

- Privacy policy: https://roidnet.com/links/app-privacy.html .
- Terms of use: https://roidnet.com/links/app-terms.html .
- Support email: info@roidnet.com, the address the app itself shows in Settings.
- Support URL for the App Store record: https://roidnet.com/ (the company site, which carries the contact address).
- No phone number goes in any listing field. The app shows +905510185488 in Settings; the listing still does not print it, because the stores take a support email and not a number.

## Claims in this copy, and where each was checked

| Claim | Checked against |
| --- | --- |
| 12 lessons | `lib/features/learn_tab.dart` `lessonCount`; `test/store_copy_counts_test.dart` holds the copy to it |
| 3,000.00 at 50/30/20 gives 1,500.00, 900.00 and 600.00 | `lib/core/budget_math.dart`, recomputed by the same test |

## Language

The UI, the lessons and the store copy are in English and Arabic.

## Ads

The app carries a live Google AdMob banner. The app id and the banner unit are in `lib/core/ads/ad_config.dart`, and the SDK starts on launch behind Google's UMP consent form. The Play "contains ads" answer and every data-safety and App Privacy answer about the advertising identifier are the ads-on set, recorded in `docs/store/store-forms.md`.

## 2026-12-15 upgrade (1.0.1+4) — supersedes the copy above where they differ

Daily budget tool: Today safe-to-spend, two-step expense entry, goals
(1 free), month report + free CSV, Pro forecast + snowball/avalanche
debt plans, 12 lessons (4 free). Six products everywhere:
weekly $2.99 / monthly $4.99 / yearly $24.99 / lifetime $49.99, plus
welcome yearly_discount $14.99 and lifetime_discount $29.99 shown once
after the first paywall is closed. Play: 4 subscriptions ACTIVE;
lifetime + lifetime_discount blocked by Play 400 billing permission
until a build declaring BILLING is uploaded, then rerun
store_tool play products. Apple: all 6 READY_TO_SUBMIT (yearly_discount
in Pro group 22709473 at yearly's level 3). RevenueCat projabd73575:
12 products, default = originals, welcome = weekly/monthly +
yearly_discount/lifetime_discount. Listings, subtitles, keywords
(99/99), promo and review notes updated en/ar with EULA footer;
screenshots recaptured from the 1.0.1 UI (store_images.yml) and
uploaded: Apple 10/10 COMPLETE en-US/ar-SA x 6.7/6.1, header+search
placed, Play 8/8 + feature + icon per language.
