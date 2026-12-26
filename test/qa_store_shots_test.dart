// Store listing screenshots at 1080 by 2160, which is 2:1, the tallest a Play
// listing screenshot may be.
//   QA_SHOTS=1 QA_LOCALE=en QA_OUT=store/frames/capture/en \
//     flutter test test/qa_store_shots_test.dart
// Output: $QA_OUT/bp-01-today.png ... bp-10-settings.png
// CI: .github/workflows/store_images.yml captures both locales, designs
// the store sets from these real frames and commits them.
//
// The frames go through the real app root, so what they show is the app's own
// theme, direction and debug-banner setting rather than a harness's.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/config/app_config.dart';
import 'package:budgetplanner/core/billing.dart';
import 'package:budgetplanner/core/daily_budget.dart';
import 'package:budgetplanner/core/debt.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/bills_page.dart';
import 'package:budgetplanner/features/debts_page.dart';
import 'package:budgetplanner/features/paydays_page.dart';
import 'package:budgetplanner/features/planner_tab.dart';
import 'package:budgetplanner/main.dart';

import 'frame_edges.dart';

// A fixed clock, not DateTime.now(): the frames carry dates, so a golden
// recorded from the real clock is a picture of the day it was recorded and
// fails the next morning. Same rule as the app's own clock seam.
// 20 December is chosen to sit mid-period - payday is the 25th, so the period
// that contains it runs 26 November to 23 December. If the period length or the
// payday rule changes, move this date so it stays mid-period: on a boundary the
// frames change for a reason that looks like a bug.
final _today = DateTime(2026, 12, 20, 12);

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
  testWidgets('budgetplanner store shots', (tester) async {
    if (Platform.environment['QA_SHOTS'] != '1') {
      markTestSkipped('needs QA_SHOTS=1; the frames are taken in CI');
      return;
    }
    final locale = Platform.environment['QA_LOCALE'] ?? 'ar';
    // Default under build/, not /downloads: /downloads is a scratch mount that
    // gets cleared, and a run with no QA_OUT should do the harmless thing.
    final outDir = Platform.environment['QA_OUT'] ?? 'build/store_shots';
    Directory(outDir).createSync(recursive: true);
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

    // Pro, because a store frame may not offer a tier or draw its boundary:
    // store frames show the product at full value; the paywall is not the product.
    // Without this every frame carried the Pro chip on the forecast row and the
    // locked-lesson row, and the set has been shot in the free state since it began.
    SharedPreferences.setMockInitialValues({'locale': locale, 'payday': 25, 'is_premium': true});
    final store = await Store.open();
    // Billing.start is what reads the seeded entitlement into Billing.isPro, and
    // it is only ever called from main(), which this test does not run - so the
    // seed above was written and never read and every frame drew the free state.
    // This line stands in for Billing.start, which the test never runs: calling
    // the real one here hangs, because its store SDK call has no platform channel
    // in a widget test and never returns (the run timed out at ten minutes).
    Billing.isPro.value = store.cachedPro;
    await store.setCategories([
      const Category(
        id: 'home',
        nameEn: 'Home and bills',
        nameAr: 'البيت والفواتير',
        plannedCents: 180000,
      ),
      const Category(
        id: 'food',
        nameEn: 'Food and shopping',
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
        id: 'health',
        nameEn: 'Health',
        nameAr: 'الصحة',
        plannedCents: 15000,
      ),
      const Category(
        id: 'school',
        nameEn: 'School',
        nameAr: 'المدرسة',
        plannedCents: 30000,
      ),
    ]);
    final now = _today;
    await store.setBills([
      Bill(
        id: 'rent',
        nameEn: 'Rent',
        nameAr: 'الإيجار',
        categoryId: 'home',
        cents: 180000,
        dayOfMonth: now.add(const Duration(days: 6)).day,
      ),
      Bill(
        id: 'phone',
        nameEn: 'Phone',
        nameAr: 'الهاتف',
        categoryId: 'home',
        cents: 4500,
        dayOfMonth: now.add(const Duration(days: 11)).day,
      ),
      // Four bills so the page reads as a real month and the list runs to the
      // bottom of the screen: the tablet frame shows the whole screen, and a
      // shorter list left a white band under the add button. A fifth bill
      // pushed the button past the bottom edge instead.
      Bill(
        id: 'internet',
        nameEn: 'Internet',
        nameAr: 'الإنترنت',
        categoryId: 'home',
        cents: 3800,
        dayOfMonth: now.add(const Duration(days: 16)).day,
      ),
      Bill(
        id: 'power',
        nameEn: 'Electricity',
        nameAr: 'الكهرباء',
        categoryId: 'home',
        cents: 9600,
        dayOfMonth: now.add(const Duration(days: 9)).day,
      ),
    ]);
    final start = store.frame.startOf(now);
    await store.setEntries([
      Entry(
        id: 'e1',
        categoryId: 'food',
        cents: 32500,
        date: start.add(const Duration(days: 2)),
      ),
      Entry(
        id: 'e2',
        categoryId: 'transport',
        cents: 8400,
        date: start.add(const Duration(days: 3)),
      ),
      Entry(id: 'e3', categoryId: 'food', cents: 4200, date: now),
      Entry(
        id: 'e4',
        categoryId: 'health',
        cents: 2400,
        date: start.add(const Duration(days: 1)),
      ),
      Entry(
        id: 'e5',
        categoryId: 'school',
        cents: 9600,
        date: start.add(const Duration(days: 4)),
      ),
      Entry(
        id: 'e6',
        categoryId: 'school',
        cents: 6450,
        date: start.add(const Duration(days: 6)),
      ),
      // Two earlier periods, so the history card has real periods to list:
      // it draws nothing until spending exists behind it.
      Entry(
        id: 'e7',
        categoryId: 'food',
        cents: 51200,
        date: start.subtract(const Duration(days: 24)),
      ),
      Entry(
        id: 'e8',
        categoryId: 'transport',
        cents: 18800,
        date: start.subtract(const Duration(days: 30)),
      ),
      Entry(
        id: 'e9',
        categoryId: 'home',
        cents: 145000,
        date: start.subtract(const Duration(days: 54)),
      ),
      Entry(
        id: 'e10',
        categoryId: 'food',
        cents: 60300,
        date: start.subtract(const Duration(days: 60)),
      ),
    ]);
    await store.setDebts([
      Debt(
        id: 'd1',
        name: locale == 'ar' ? 'بطاقة ائتمان' : 'Credit card',
        principalCents: 120000,
        annualBps: 1200,
        paymentCents: 11000,
      ),
      Debt(
        id: 'd2',
        name: locale == 'ar' ? 'قرض سيارة' : 'Car loan',
        principalCents: 4800000,
        annualBps: 950,
        paymentCents: 145000,
      ),
      Debt(
        id: 'd3',
        name: locale == 'ar' ? 'تقسيط هاتف' : 'Phone instalments',
        principalCents: 240000,
        annualBps: 0,
        paymentCents: 20000,
      ),
    ]);
    await store.setDone({
      'l1',
      'l2',
      'l3',
      'l4',
      'l5',
      'l6',
      'l7',
      'l8',
      'l9',
      'l10',
      'l11',
    });
    await store.setGoals([
      SavingsGoal(
        id: 'trip',
        name: locale == 'ar' ? 'رحلة العائلة' : 'Family trip',
        targetCents: 300000,
        savedCents: 185000,
      ),
      SavingsGoal(
        id: 'fund',
        name: locale == 'ar' ? 'صندوق الطوارئ' : 'Emergency fund',
        targetCents: 600000,
        savedCents: 240000,
      ),
      SavingsGoal(
        id: 'laptop',
        name: locale == 'ar' ? 'حاسوب جديد' : 'New laptop',
        targetCents: 450000,
        savedCents: 90000,
      ),
    ]);
    // The same currency in every language. This read `locale == 'ar' ? 'SAR' : 'USD'`, so the
    // Arabic set showed the same figures as Saudi riyals and the English set as dollars - the
    // exact defect cb198e9 fixed in the app, left standing in the harness that draws the store
    // art. capture_seed.dart already pins the currency for the same reason; this line was
    // overriding it.
    await store.setCurrency(AppConfig.defaultCurrency);

    // A phone frame by default; QA_W/QA_H/QA_DPR capture a tablet instead, at
    // the logical size the tablet reports so the layout is the real one.
    final shotWidth =
        double.tryParse(Platform.environment['QA_W'] ?? '') ?? 1080;
    final shotHeight =
        double.tryParse(Platform.environment['QA_H'] ?? '') ?? 2160;
    final dpr = double.tryParse(Platform.environment['QA_DPR'] ?? '') ?? 3;
    tester.view.physicalSize = Size(shotWidth, shotHeight);
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);

    final theme = ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      fontFamilyFallback: const ['LatinFallback'],
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
    );
    final key = GlobalKey();
    final s = S(locale);

    final alignEdges = Platform.environment['QA_ALIGN'] == '1';

    Future<void> shot(String name) async {
      // A tablet frame shows the whole screen, so an edge that cuts a line or
      // a card reads as a broken screen. The phone frames are composed from a
      // crop and keep their own offsets, so this runs only when asked.
      if (alignEdges) {
        await alignFrameEdges(tester, label: name);
      }
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: dpr);
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('$outDir/bp-$name.png')
            .writeAsBytesSync(data.buffer.asUint8List());
        image.dispose();
      });
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: BudgetPlanner(store: store, themeOverride: theme),
      ),
    );
    await tester.pumpAndSettle();
    await shot('01-today');

    Future<void> tab(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    // A phone page is one list; a tablet page is two panes that scroll on their
    // own, so the section tile may be in either of them and may not be built
    // yet. Walk every vertical list down until the tile exists, then bring it
    // into view.
    Future<void> reveal(Finder f) async {
      for (var step = 0; step < 10 && f.evaluate().isEmpty; step++) {
        for (final e in find.byType(Scrollable).evaluate().toList()) {
          final state = (e as StatefulElement).state as ScrollableState;
          if (state.position.axis != Axis.vertical) continue;
          final target = (state.position.pixels + 240).clamp(
            0.0,
            state.position.maxScrollExtent,
          );
          state.position.jumpTo(target);
        }
        await tester.pumpAndSettle();
      }
      if (f.evaluate().isNotEmpty) {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
      }
    }

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    Future<void> push(Widget page, String name) async {
      navigator.push(MaterialPageRoute(builder: (_) => page));
      await tester.pumpAndSettle();
      await shot(name);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }

    await tab(s.t('tab_budget'));
    await shot('02-budget');
    await tab(s.t('tab_today'));
    await reveal(find.text(s.t('section_goals')));
    await tester.tap(find.text(s.t('section_goals')));
    await tester.pumpAndSettle();
    await shot('03-goals');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await reveal(find.text(s.t('section_reports')));
    await tester.tap(find.text(s.t('section_reports')));
    await tester.pumpAndSettle();
    await shot('04-reports');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await push(BillsPage(store: store, s: s), '05-bills');
    await push(
      Scaffold(
        appBar: AppBar(title: Text(s.t('tab_calc'))),
        body: PlannerTab(s: s),
      ),
      '06-calc',
    );
    await push(
      PaydaysPage(store: store, s: s, today: _today),
      '07-paydays',
    );
    await push(DebtsPage(store: store, s: s), '08-debts');
    await tab(s.t('tab_course'));
    await shot('09-course');
    await tab(s.t('tab_settings'));
    await shot('10-settings');
  });
}
