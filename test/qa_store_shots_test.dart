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
    ]);
    await store.setDone({'l1', 'l2'});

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
    await shot('01-period');

    Future<void> tab(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tab(s.t('tab_calc'));
    // The result card sits below the four inputs; a listing frame that cuts it
    // in half shows the form and hides the answer.
    // Scrolled to the end, so the frame ends on the answer card and the note
    // under it instead of slicing an input field behind the app bar.
    await tester.drag(find.byType(ListView).first, const Offset(0, -175));
    await tester.pumpAndSettle();
    await shot('02-calculator');
    await tab(s.t('tab_course'));
    await shot('03-course');

    await tester.tap(find.byKey(const ValueKey('lesson-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.t('show_answer')));
    await tester.pumpAndSettle();
    await shot('04-lesson');

    // Back to the period screen, then into the debts page the way the app
    // opens it.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tab(s.t('tab_period'));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(builder: (_) => DebtsPage(store: store, s: s)),
    );
    await tester.pumpAndSettle();
    await shot('05-debts');
  });
}
