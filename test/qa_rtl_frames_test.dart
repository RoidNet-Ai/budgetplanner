// Frames proving direction comes from the app root in Arabic.
//   QA_SHOTS=1 flutter test --update-goldens test/qa_rtl_frames_test.dart
// Output: test/goldens/paydays-root-390.png, dialog-root-390.png
//
// Both screens are reached through the real app widget, so what the frame shows
// is what the root's Directionality produces, not a wrapper a test supplied. A
// frame taken inside a test's own Directionality would prove nothing: it would
// pass whether or not the app sets direction at the root.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/debt.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/debts_page.dart';
import 'package:budgetplanner/features/paydays_page.dart';
import 'package:budgetplanner/main.dart';
import 'package:clock/clock.dart';

// A fixed clock, not DateTime.now(): the frames carry dates, so a golden
// recorded from the real clock is a picture of the day it was recorded and
// fails the next morning. Same rule as the app's own clock seam.
// 20 December is chosen to sit mid-period - payday is the 25th, so the period
// that contains it runs 26 November to 23 December. If the period length or the
// payday rule changes, move this date so it stays mid-period: on a boundary the
// frames change for a reason that looks like a bug.
final _today = DateTime(2026, 12, 20, 12);

/// Runs [body] with the app's clock pinned to [_today].
///
/// lib/ reads the date through package:clock, so the frames are a picture of
/// 20 December 2026 rather than of the day the capture ran. Without this the
/// period and today frames move every midnight, which is how budgetplanner's
/// store art and its goldens came to disagree with each other.
Future<void> _pinned(Future<void> Function() body) =>
    withClock(Clock.fixed(_today), body);

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    if (!File(path).existsSync()) continue;
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

/// The app's own look, plus the font stack this machine can draw. The frames
/// go through the real root, so the font arrives through it.
ThemeData _theme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'Roboto',
  fontFamilyFallback: const ['LatinFallback'],
  colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
);

void main() {
  testWidgets(
    'paydays page and a dialog, in Arabic, from the app root',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) => _pinned(() async {
      const noto = '/usr/share/fonts/truetype/noto';
      // One face per family, and the Arabic face first. Two regular-weight
      // faces in one family makes the engine pick by weight, and it picked the
      // Latin one, which has no Arabic decimal separator: the money lost its
      // separator and the no-break space drew as a box. Missing glyphs are
      // what fontFamilyFallback is for, so the faces that carry the middle dot
      // go there instead.
      await _font('Roboto', [
        '$noto/NotoSansArabic-Regular.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
      ]);
      await _font('LatinFallback', [
        '$noto/NotoSans-Regular.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      ]);
      await _font('MaterialIcons', [
        '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);

      SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
      final store = await Store.open();
      await store.setCategories([
        const Category(
          id: 'home',
          nameEn: 'Home and bills',
          nameAr: 'البيت والفواتير',
          plannedCents: 180000,
        ),
      ]);
      await store.setBills([
        const Bill(
          id: 'rent',
          nameEn: 'Rent',
          nameAr: 'الإيجار',
          categoryId: 'home',
          cents: 180000,
          dayOfMonth: 26,
        ),
        const Bill(
          id: 'phone',
          nameEn: 'Phone',
          nameAr: 'الهاتف',
          categoryId: 'home',
          cents: 4500,
          dayOfMonth: 5,
        ),
      ]);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BudgetPlanner(store: store, themeOverride: _theme()),
      );
      await tester.pumpAndSettle();

      // A pushed page, reached the way the app reaches it.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              PaydaysPage(store: store, s: S('ar'), today: _today),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(PaydaysPage),
        matchesGoldenFile('goldens/paydays-root-390.png'),
      );

      navigator.pop();
      await tester.pumpAndSettle();
      // One of the six dialogs that used to inherit left to right: the record
      // spending dialog, opened from its own button on the period screen. The
      // app opens on today now, so reach the period tab the way a person does
      // instead of assuming the period screen is the first thing shown.
      await tester.tap(find.text(S('ar').t('tab_budget')));
      await tester.pumpAndSettle();
      final add = find.text(S('ar').t('add_spending'));
      await tester.scrollUntilVisible(
        add,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(add);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/dialog-root-390.png'),
      );
    }),
  );

  testWidgets(
    'the two pay cycles, in Arabic',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) => _pinned(() async {
      const noto = '/usr/share/fonts/truetype/noto';
      await _font('Roboto', [
        '$noto/NotoSansArabic-Regular.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
      ]);
      await _font('LatinFallback', [
        '$noto/NotoSans-Regular.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      ]);
      await _font('MaterialIcons', [
        '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);
      SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
      final store = await Store.open();
      await store.setCategories([
        const Category(
          id: 'home',
          nameEn: 'Home and bills',
          nameAr: 'البيت والفواتير',
          plannedCents: 180000,
        ),
      ]);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BudgetPlanner(store: store, themeOverride: _theme()),
      );
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              PaydaysPage(store: store, s: S('ar'), today: _today),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(PaydaysPage),
        matchesGoldenFile('goldens/schedule-monthly-390.png'),
      );

      await store.setPaySchedule(
        PaySchedule.fourWeekly(DateTime(2026, 10, 29)),
      );
      navigator.pop();
      await tester.pumpAndSettle();
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              PaydaysPage(store: store, s: S('ar'), today: _today),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(PaydaysPage),
        matchesGoldenFile('goldens/schedule-fourweekly-390.png'),
      );
    }),
  );

  testWidgets(
    'the debts screen in Arabic',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) => _pinned(() async {
      const noto = '/usr/share/fonts/truetype/noto';
      await _font('Roboto', [
        '$noto/NotoSansArabic-Regular.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
      ]);
      await _font('LatinFallback', [
        '$noto/NotoSans-Regular.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      ]);
      await _font('MaterialIcons', [
        '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);
      SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
      final store = await Store.open();
      await store.setDebts(const [
        // The worked example: 1,200.00 at 12% paying 110.00.
        Debt(
          id: 'd1',
          name: 'سيارة',
          principalCents: 120000,
          annualBps: 1200,
          paymentCents: 11000,
        ),
        // A payment that only covers the interest.
        Debt(
          id: 'd2',
          name: 'بطاقة',
          principalCents: 1000000,
          annualBps: 1200,
          paymentCents: 10000,
        ),
      ]);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BudgetPlanner(store: store, themeOverride: _theme()),
      );
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute(
          builder: (_) => DebtsPage(store: store, s: S('ar')),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(DebtsPage),
        matchesGoldenFile('goldens/debts-390.png'),
      );
    }),
  );
}
