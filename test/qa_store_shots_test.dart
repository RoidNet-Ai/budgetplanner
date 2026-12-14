// Store listing screenshots at 1080 by 2160, which is 2:1, the tallest a Play
// listing screenshot may be.
//   QA_SHOTS=1 flutter test test/qa_store_shots_test.dart
// Output: /downloads/bp-01-period.png ... bp-05-debts.png
//
// The frames go through the real app root, so what they show is the app's own
// theme, direction and debug-banner setting rather than a harness's. A frame
// taken inside a test's own MaterialApp would have shown a debug banner that the
// app never draws.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/debt.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/debts_page.dart';
import 'package:budgetplanner/features/learn_tab.dart';
import 'package:budgetplanner/main.dart';

import 'frame_edges.dart';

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
      markTestSkipped('needs QA_SHOTS=1; the frames are taken locally');
      return;
    }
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
    final now = DateTime.now();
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
    ]);
    await store.setDebts([
      const Debt(
        id: 'd1',
        name: 'بطاقة ائتمان',
        principalCents: 120000,
        annualBps: 1200,
        paymentCents: 11000,
      ),
      const Debt(
        id: 'd2',
        name: 'قرض سيارة',
        principalCents: 4800000,
        annualBps: 950,
        paymentCents: 145000,
      ),
      const Debt(
        id: 'd3',
        name: 'تقسيط هاتف',
        principalCents: 240000,
        annualBps: 0,
        paymentCents: 20000,
      ),
    ]);
    await store.setDone({'l1', 'l2', 'l3', 'l4', 'l5', 'l6', 'l7', 'l8', 'l9', 'l10', 'l11'});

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
    final s = S('ar');

    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 3);
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/bp-$name.png').writeAsBytesSync(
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
    await alignFrameEdges(tester, label: '01-period');
    await shot('01-period');

    Future<void> tab(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tab(s.t('tab_calc'));
    // From the end of the list, so the frame carries the result card rather
    // than the form alone.
    await alignFrameEdges(tester, label: '02-calculator', fromEnd: true);
    await shot('02-calculator');
    await tab(s.t('tab_course'));
    await alignFrameEdges(tester, label: '03-course');
    await shot('03-course');

    // The last lesson, whose body is a worked example, pushed the way the
    // course list opens it.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(
        builder: (_) => LessonPage(s: s, store: store, number: 12),
      ),
    );
    await tester.pumpAndSettle();
    // The body is long enough that the practice button starts below the fold.
    await tester.scrollUntilVisible(
      find.text(s.t('show_answer')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(s.t('show_answer')));
    await tester.pumpAndSettle();
    // From the end, so the frame carries the answer and the button under it.
    await alignFrameEdges(tester, label: '04-lesson', fromEnd: true);
    await shot('04-lesson');

    // Back to the period screen, then into the debts page the way the app
    // opens it.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tab(s.t('tab_period'));
    navigator.push(
      MaterialPageRoute(builder: (_) => DebtsPage(store: store, s: s)),
    );
    await tester.pumpAndSettle();
    await alignFrameEdges(tester, label: '05-debts');
    await shot('05-debts');
  });
}
