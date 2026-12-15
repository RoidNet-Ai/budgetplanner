import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'ads/ad_config.dart';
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
  ];
  await prefs.setString('entries', jsonEncode([for (final x in entries) x.toJson()]));
  await prefs.setBool('capture_seeded', true);
}
