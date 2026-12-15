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
| In-app purchases | **no**. No billing code in this app. |  |
| Privacy policy | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html |  |
| Terms of use | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-terms.html |  |
| Support email | info@roidnet.com |  |

## App Store

| Field | en-US | ar-SA |
| --- | --- | --- |
| Name | `Budget Planner` (14 / 30) | `مخطط الميزانية` (14 / 30) |
| Subtitle | `50/30/20 budget split` (21 / 30) | `حاجات ورغبات وادخار` (19 / 30) |
| Keywords | `budget,planner,50/30/20,income,savings,money,expenses,monthly,finance,needs,wants` (81 / 100) | `ميزانية,مخطط,ادخار,دخل,مصروف,حاجات,رغبات,مال` (44 / 100) |
| Description | `description.txt` (688 / 4,000) | `description.txt` (603 / 4,000) |

| App Store record | Value |
| --- | --- |
| Category | Finance |
| Age rating | 4+ |
| Privacy policy URL | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html |
| Support URL | https://roidnet.com/ |
| Default language | English (United States) |

## Contact in the listing

- Privacy policy: https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html (English and Arabic on one page, written for these ten apps).
- Terms of use: https://roidnet-ai.github.io/roidnet-dashboard/legal/app-terms.html (English and Arabic, same page pair).
- Support email: info@roidnet.com, the address the app itself shows in Settings.
- Support URL for the App Store record: https://roidnet.com/ (the company site, which carries the contact address).
- No phone number goes in any listing field. The app shows +963 933 025 098 in Settings; the listing still does not print it, because the stores take a support email and not a number.

## Claims in this copy, and where each was checked

| Claim | Checked against |
| --- | --- |
| 12 lessons | `lib/features/learn_tab.dart` `lessonCount`; `test/store_copy_counts_test.dart` holds the copy to it |
| 3,000.00 at 50/30/20 gives 1,500.00, 900.00 and 600.00 | `lib/core/budget_math.dart`, recomputed by the same test |

## Language

The UI, the lessons and the store copy are in English and Arabic. The Arabic has not been reviewed by a native speaker, and the listing says so.

## Ads

The app carries a live Google AdMob banner. The app id and the banner unit are in `lib/core/ads/ad_config.dart`, and the SDK starts on launch behind Google's UMP consent form. The Play "contains ads" answer and every data-safety and App Privacy answer about the advertising identifier are the ads-on set, recorded in `docs/store/store-forms.md`.
