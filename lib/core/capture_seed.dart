import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'ads/ad_config.dart';
import 'daily_budget.dart';
import 'debt.dart';
import 'period.dart';
import 'store.dart';

/// Capture builds only: a store frame may not open on a column of zeros.
///
/// This writes an ordinary few weeks of a person's own spending and plans, so
/// the month view shows real figures instead of 0.00 everywhere. It runs only
/// when the screenshot job builds with CAPTURE_MODE, the same flag that turns
/// ads off for those frames; a shipped build never calls it, and it writes
/// nothing once the device has been seeded.
Future<void> seedCaptureHistory(SharedPreferences prefs) async {
  if (!AdConfig.captureMode) return;
  if (prefs.getBool('capture_seeded') == true) return;

  // The store set is captured in the listing's language. This app keeps its own
  // language setting instead of following the device, so the capture build
  // seeds the same value the reader would have picked in Settings.
  const captureLocale = String.fromEnvironment('CAPTURE_LOCALE', defaultValue: 'en');
  await prefs.setString('locale', captureLocale);

  // A course frame may not open on "0 of 12 lessons done": three lessons read
  // is what an ordinary week looks like.
  await prefs.setStringList('done', ['l1', 'l2', 'l3']);
  // Store frames show the app in use, not its first-run flow.
  await prefs.setBool('onboardingSeen', true);
  await prefs.setBool('paywallShown', true);
  await prefs.setBool('welcomePaywallShown', true);
  // A person who has been using this app for a while and pays for it: that is
  // the state the goals and forecast screens are worth looking at in. The
  // entitlement cache is the same flag the app reads before RevenueCat answers.
  await prefs.setBool('is_premium', true);
  await prefs.setString('currency', captureLocale == 'ar' ? 'SAR' : 'USD');

  const planned = <String, int>{
    'home': 120000,
    'food': 95000,
    'transport': 40000,
    'health': 25000,
    'school': 30000,
    'debt': 55000,
    'saving': 60000,
  };
  final cats = [
    for (final c in seedCategories)
      c.copyWith(plannedCents: planned[c.id] ?? c.plannedCents),
  ];
  await prefs.setString('categories', jsonEncode([for (final c in cats) c.toJson()]));

  final now = DateTime.now();
  Entry e(String id, String cat, int cents, int daysAgo) => Entry(
        id: id,
        categoryId: cat,
        cents: cents,
        date: now.subtract(Duration(days: daysAgo)),
      );
  final entries = <Entry>[
    e('c1', 'home', 42000, 13),
    e('c2', 'home', 18500, 9),
    e('c3', 'home', 9900, 2),
    e('c4', 'food', 12800, 12),
    e('c5', 'food', 7450, 11),
    e('c6', 'food', 15300, 8),
    e('c7', 'food', 6100, 5),
    e('c8', 'food', 9350, 1),
    e('c9', 'transport', 4200, 10),
    e('c10', 'transport', 3800, 7),
    e('c11', 'transport', 5100, 3),
    e('c12', 'health', 2600, 9),
    e('c13', 'health', 7400, 2),
    e('c14', 'school', 5500, 12),
    e('c15', 'school', 4200, 6),
    e('c16', 'debt', 18000, 13),
    e('c17', 'debt', 18000, 1),
    e('c18', 'saving', 15000, 12),
    e('c19', 'saving', 15000, 1),
    e('c20', 'food', 3250, 0),
  ];
  await prefs.setString('entries', jsonEncode([for (final x in entries) x.toJson()]));

  // Bills, a goal and debts, so the daily home, goals and forecast frames
  // show the app in use rather than empty states. Bill days are relative
  // to today so the next bill is always still ahead in the frame.
  final bills = [
    Bill(
      id: 'rent',
      nameEn: 'Rent',
      nameAr: 'الإيجار',
      categoryId: 'home',
      cents: 95000,
      dayOfMonth: now.add(const Duration(days: 6)).day,
    ),
    Bill(
      id: 'phone',
      nameEn: 'Phone',
      nameAr: 'الهاتف',
      categoryId: 'home',
      cents: 21500,
      dayOfMonth: now.add(const Duration(days: 11)).day,
    ),
    Bill(
      id: 'electricity',
      nameEn: 'Electricity',
      nameAr: 'الكهرباء',
      categoryId: 'home',
      cents: 34800,
      dayOfMonth: now.add(const Duration(days: 3)).day,
    ),
    Bill(
      id: 'internet',
      nameEn: 'Internet',
      nameAr: 'الإنترنت',
      categoryId: 'home',
      cents: 16000,
      dayOfMonth: now.add(const Duration(days: 17)).day,
    ),
    Bill(
      id: 'gym',
      nameEn: 'Gym',
      nameAr: 'النادي',
      categoryId: 'health',
      cents: 9000,
      dayOfMonth: now.add(const Duration(days: 21)).day,
    ),
    Bill(
      id: 'insurance',
      nameEn: 'Car insurance',
      nameAr: 'تأمين السيارة',
      categoryId: 'transport',
      cents: 47000,
      dayOfMonth: now.add(const Duration(days: 26)).day,
    ),
  ];
  await prefs.setString('bills', jsonEncode([for (final b in bills) b.toJson()]));
  // Three goals at different stages, because one goal on a tablet screen is a
  // card floating in empty space: the review's "half the frame is empty"
  // complaint was a seed problem, not a layout problem.
  final goals = [
    SavingsGoal(
      id: 'trip',
      name: captureLocale == 'ar' ? 'رحلة العائلة' : 'Family trip',
      targetCents: 300000,
      savedCents: 185000,
    ),
    SavingsGoal(
      id: 'laptop',
      name: captureLocale == 'ar' ? 'حاسوب جديد' : 'New laptop',
      targetCents: 120000,
      savedCents: 42000,
    ),
    SavingsGoal(
      id: 'safety',
      name: captureLocale == 'ar' ? 'مال الأمان' : 'Safety money',
      targetCents: 500000,
      savedCents: 265000,
    ),
  ];
  await prefs.setString('goals', jsonEncode([for (final g in goals) g.toJson()]));
  final debts = [
    const Debt(
      id: 'card',
      name: 'Card',
      principalCents: 120000,
      annualBps: 1200,
      paymentCents: 11000,
    ),
    const Debt(
      id: 'phone-loan',
      name: 'Phone instalment',
      principalCents: 60000,
      annualBps: 0,
      paymentCents: 10000,
    ),
  ];
  await prefs.setString('debts', jsonEncode([for (final d in debts) d.toJson()]));
  await prefs.setInt('expectedIncome', 420000);
  await prefs.setBool('capture_seeded', true);
}
