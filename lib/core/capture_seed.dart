import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'ads/ad_config.dart';
import 'config/app_config.dart';
import 'daily_budget.dart';
import 'debt.dart';
import 'period.dart';
import 'store.dart';
import 'package:clock/clock.dart';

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
  // One currency for every capture, whatever the interface language: the same
  // figures in two languages must not read as two different currencies.
  await prefs.setString('currency', AppConfig.defaultCurrency);
  // Pro, because a store frame may not offer a tier or draw its boundary:
  // store frames show the product at full value; the paywall is not the product.
  // Without this every frame carried a Pro chip on the forecast row, the goals
  // page told the reader Pro opens more goals, and the lesson list marked eight
  // of twelve rows. A subscriber's app is a real state.
  await prefs.setBool('is_premium', true);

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

  final now = clock.now();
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
    e('c21', 'food', 8900, 20),
    e('c22', 'food', 11400, 18),
    e('c23', 'food', 6200, 16),
    e('c24', 'food', 14950, 14),
    e('c25', 'transport', 3400, 19),
    e('c26', 'transport', 4600, 15),
    e('c27', 'transport', 3900, 6),
    e('c28', 'home', 7200, 21),
    e('c29', 'home', 5400, 17),
    e('c30', 'health', 9100, 20),
    e('c31', 'health', 3300, 11),
    e('c32', 'school', 6800, 19),
    e('c33', 'school', 2400, 9),
    e('c34', 'debt', 9000, 20),
    e('c35', 'saving', 7500, 19),
    e('c36', 'food', 7800, 4),
    e('c37', 'food', 4300, 3),
    e('c38', 'transport', 2900, 2),
    e('c39', 'home', 6100, 5),
    e('c40', 'health', 5200, 4),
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
      id: 'internet',
      nameEn: 'Internet',
      nameAr: 'الإنترنت',
      categoryId: 'home',
      cents: 18900,
      dayOfMonth: now.add(const Duration(days: 2)).day,
    ),
    Bill(
      id: 'electricity',
      nameEn: 'Electricity',
      nameAr: 'الكهرباء',
      categoryId: 'home',
      cents: 26400,
      dayOfMonth: now.add(const Duration(days: 16)).day,
    ),
    Bill(
      id: 'gym',
      nameEn: 'Gym',
      nameAr: 'النادي',
      categoryId: 'health',
      cents: 12000,
      dayOfMonth: now.add(const Duration(days: 21)).day,
    ),
  ];
  await prefs.setString('bills', jsonEncode([for (final b in bills) b.toJson()]));
  // Four goals, not one: the goals page measured 37% of a ten-inch frame and
  // 47% of a seven-inch one, which is the empty space a reviewer names. A month
  // in, a person has more than one thing saved for.
  final goals = [
    SavingsGoal(
      id: 'trip',
      name: captureLocale == 'ar' ? 'رحلة العائلة' : 'Family trip',
      targetCents: 300000,
      savedCents: 185000,
    ),
    SavingsGoal(
      id: 'car',
      name: captureLocale == 'ar' ? 'صيانة السيارة' : 'Car service',
      targetCents: 120000,
      savedCents: 74000,
    ),
    SavingsGoal(
      id: 'school',
      name: captureLocale == 'ar' ? 'رسوم المدرسة' : 'School fees',
      targetCents: 450000,
      savedCents: 210000,
    ),
    SavingsGoal(
      id: 'emergency',
      name: captureLocale == 'ar' ? 'طوارئ' : 'Emergency fund',
      targetCents: 600000,
      savedCents: 128000,
    ),
    // Four goals took the page from 37% to 55% of a ten-inch frame; the page is
    // a list of goal cards, so more goals is the honest way to fill it. Six is
    // still ordinary for someone a month in.
    SavingsGoal(
      id: 'laptop',
      name: captureLocale == 'ar' ? 'حاسوب جديد' : 'New laptop',
      targetCents: 220000,
      savedCents: 96000,
    ),
    SavingsGoal(
      id: 'eid',
      name: captureLocale == 'ar' ? 'العيد' : 'Eid',
      targetCents: 80000,
      savedCents: 52000,
    ),
    SavingsGoal(
      id: 'bike',
      name: captureLocale == 'ar' ? 'دراجة' : 'Bike',
      targetCents: 90000,
      savedCents: 31000,
    ),
    SavingsGoal(
      id: 'gift',
      name: captureLocale == 'ar' ? 'هدية' : 'Gift fund',
      targetCents: 60000,
      savedCents: 44000,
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
