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
    final outDir = Platform.environment['QA_OUT'] ?? '/downloads';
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

    SharedPreferences.setMockInitialValues({'locale': locale, 'payday': 25});
    final store = await Store.open();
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
        nameAr: 'الطعام والتسوق',
        plannedCents: 90000,
      ),
      const Category(
        id: 'transport',
        nameEn: 'Transport',
        nameAr: 'المواصلات',
        plannedCents: 30000,
      ),
    ]);
    final now = DateTime.now();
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
    await store.setDone({'l1', 'l2', 'l3', 'l4', 'l5', 'l6', 'l7', 'l8', 'l9', 'l10', 'l11'});
    await store.setGoals([
      SavingsGoal(
        id: 'trip',
        name: locale == 'ar' ? 'رحلة العائلة' : 'Family trip',
        targetCents: 300000,
        savedCents: 185000,
      ),
    ]);
    await store.setCurrency(locale == 'ar' ? 'SAR' : 'USD');

    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final theme = ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      fontFamilyFallback: const ['LatinFallback'],
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
    );
    final key = GlobalKey();
    final s = S(locale);

    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 3);
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('$outDir/bp-$name.png').writeAsBytesSync(
          data.buffer.asUint8List(),
        );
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
    await tester.scrollUntilVisible(find.text(s.t('section_goals')), 300);
    await tester.tap(find.text(s.t('section_goals')));
    await tester.pumpAndSettle();
    await shot('03-goals');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(s.t('section_reports')), 300);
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
      PaydaysPage(store: store, s: s, today: DateTime.now()),
      '07-paydays',
    );
    await push(DebtsPage(store: store, s: s), '08-debts');
    await tab(s.t('tab_course'));
    await shot('09-course');
    await tab(s.t('tab_settings'));
    await shot('10-settings');
  });
}
