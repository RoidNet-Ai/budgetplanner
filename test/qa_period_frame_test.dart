// Frames of the pay-period screen, rendered locally.
//   QA_SHOTS=1 flutter test --update-goldens test/qa_period_frame_test.dart
// Output: test/goldens/period-<width>.png
//
// This exists because budgetplanner's repository is private and gets no runner,
// so there is no emulator frame. A golden of the real screen, drawn with an
// Arabic-capable font, is weaker than a device frame and far stronger than a
// description. Two widths are captured because a row that fits at 390 can
// overflow on a small phone.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';
import 'package:budgetplanner/features/period_tab.dart';
import 'package:budgetplanner/features/planner_tab.dart';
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

void main() {
  const noto = '/usr/share/fonts/truetype/noto';

  testWidgets(
    'pay period frames',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) => _pinned(() async {
      // Arabic coverage first, then a Latin font in the same family so digits
      // and punctuation are not left to a fallback that may not carry them.
      await _font('Roboto', [
        '$noto/NotoSansArabic-Regular.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
      ]);
      // One face per family: the engine picks a single face for a style, so
      // Latin letters and punctuation such as the parenthesis need a family of
      // their own, named as a fallback in the theme below. Without this the
      // frame draws tofu boxes where the app on a device draws brackets.
      await _font('LatinFallback', [
        '$noto/NotoSans-Regular.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      ]);
      await _font('MaterialIcons', [
        '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);

      SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
      final store = await Store.open();
      final now = _today;
      await store.setCategories([
        const Category(
          id: 'home',
          nameEn: 'Home and bills',
          nameAr: 'البيت والفواتير',
          plannedCents: 180000,
        ),
        const Category(
          id: 'food',
          nameEn: 'Food and groceries',
          nameAr: 'الطعام والبقالة',
          plannedCents: 90000,
        ),
        const Category(
          id: 'transport',
          nameEn: 'Transport',
          nameAr: 'المواصلات',
          plannedCents: 30000,
        ),
        const Category(
          id: 'debt',
          nameEn: 'Debt and instalments',
          nameAr: 'الديون والأقساط',
          plannedCents: 60000,
        ),
        const Category(
          id: 'saving',
          nameEn: 'Saving',
          nameAr: 'الادخار',
          plannedCents: 40000,
        ),
      ]);
      await store.setEntries([
        Entry(
          id: 'a',
          categoryId: 'home',
          cents: 180000,
          date: DateTime(now.year, now.month, 2),
        ),
        Entry(
          id: 'b',
          categoryId: 'food',
          cents: 64000,
          date: DateTime(now.year, now.month, 4),
        ),
        Entry(
          id: 'c',
          categoryId: 'transport',
          cents: 12000,
          date: DateTime(now.year, now.month, 6),
        ),
        Entry(
          id: 'd',
          categoryId: 'food',
          cents: 14000,
          date: DateTime(now.year, now.month, 9),
        ),
        // One entry in the period before this one, so the history card has a
        // second row to compare against.
        Entry(
          id: 'f',
          categoryId: 'food',
          cents: 42000,
          // Two months back, so it lands in the period before the one on
          // screen and leaves the current numbers as they were.
          date: DateTime(now.year, now.month - 2, 26),
        ),
        // One overspent category, so the frame shows the red path too.
        Entry(
          id: 'e',
          categoryId: 'debt',
          cents: 70000,
          date: DateTime(now.year, now.month, 3),
        ),
      ]);

      // Two bills on opposite sides of the payday, so the frame shows the
      // placement rule as well as the card: one due this month, one next.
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
      await store.setBillPaid(
        DateTime(now.year, now.month - 1, 25),
        'rent',
        true,
      );

      // A four-weekly schedule, so the period on screen holds two paydays:
      // 26 November and 24 December. This is the case a person paid every
      // fourth Friday faces once a year and the monthly screen could not show.
      await store.setPaySchedule(
        PaySchedule.fourWeekly(DateTime(2026, 10, 29)),
      );

      final s = S('ar');
      for (final width in [390.0, 320.0]) {
        tester.view.physicalSize = Size(width * 3, 844 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              fontFamily: 'Roboto',
              fontFamilyFallback: const ['LatinFallback'],
            ),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PeriodTab(store: store, s: s),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await expectLater(
          find.byType(PeriodTab),
          matchesGoldenFile('goldens/period-${width.toInt()}.png'),
        );
        // The history card sits at the end of the list, so it needs its own
        // frame rather than a claim that it is there.
        await tester.drag(find.byType(ListView), const Offset(0, -1400));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(PeriodTab),
          matchesGoldenFile('goldens/period-end-${width.toInt()}.png'),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    }),
  );

  testWidgets(
    'calculator frame in Arabic',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) => _pinned(() async {
      const noto = '/usr/share/fonts/truetype/noto';
      await _font('Roboto', [
        '$noto/NotoSansArabic-Regular.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
      ]);
      // One face per family: the engine picks a single face for a style, so
      // Latin letters and punctuation such as the parenthesis need a family of
      // their own, named as a fallback in the theme below. Without this the
      // frame draws tofu boxes where the app on a device draws brackets.
      await _font('LatinFallback', [
        '$noto/NotoSans-Regular.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      ]);
      await _font('MaterialIcons', [
        '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            fontFamily: 'Roboto',
            fontFamilyFallback: const ['LatinFallback'],
          ),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: PlannerTab(s: S('ar'))),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(PlannerTab),
        matchesGoldenFile('goldens/calc-390.png'),
      );
    }),
  );

  testWidgets(
    'next paydays frame',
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
      await store.setPaySchedule(
        PaySchedule.fourWeekly(DateTime(2026, 10, 29)),
      );
      await store.setCategories([
        const Category(
          id: 'home',
          nameEn: 'Home and bills',
          nameAr: 'البيت والفواتير',
          plannedCents: 180000,
        ),
        const Category(
          id: 'saving',
          nameEn: 'Saving',
          nameAr: 'الادخار',
          plannedCents: 40000,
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
      // The second payday is marked as the bonus, so the frame shows the label.
      await store.setBonusPayday(
        DateTime(2026, 12, 24),
        categoryId: 'saving',
        bonus: true,
      );
      // And the person's own plan amount, which the frame shows as their
      // number, not the app's.
      await store.setBonusAmount(DateTime(2026, 12, 24), 25000);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            fontFamily: 'Roboto',
            fontFamilyFallback: const ['LatinFallback'],
          ),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PaydaysPage(store: store, s: S('ar'), today: _today),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(PaydaysPage),
        matchesGoldenFile('goldens/paydays-390.png'),
      );
    }),
  );
}
