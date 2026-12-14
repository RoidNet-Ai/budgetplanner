import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';
import 'package:budgetplanner/features/period_tab.dart';

/// An Arabic screen writes its figures in Arabic-Indic digits, everywhere.
///
/// One Latin figure beside Arabic-Indic ones reads as two systems on one page,
/// and the paydays screen shipped exactly that: "تبدأ في اليوم 25" under a
/// toggle that said "كل ٢٨ يومًا" and cards that said "٢٥ ديسمبر". No unit test
/// saw it because every conversion looked right in isolation; the one that was
/// wrong looked up the Arabic digits by an ASCII character, found nothing and
/// passed the Latin figure through. So this reads the rendered screen instead
/// of the code, which is the only place the mistake shows.
void main() {
  void expectNoLatinDigits(WidgetTester tester, String where) {
    final bad = <String>[];
    for (final e in find.byType(RichText).evaluate()) {
      final ro = e.renderObject;
      if (ro is! RenderParagraph) continue;
      final text = ro.text.toPlainText();
      if (RegExp('[0-9]').hasMatch(text)) bad.add(text);
    }
    expect(bad, isEmpty, reason: '$where shows Latin digits: $bad');
  }

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the paydays screen writes every figure in Arabic-Indic digits', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    await store.setPaySchedule(const PaySchedule.monthly(25));
    await store.setBills([
      const Bill(
        id: 'rent',
        nameEn: 'Rent',
        nameAr: 'الإيجار',
        categoryId: 'home',
        cents: 180000,
        dayOfMonth: 26,
      ),
    ]);
    await pump(
      tester,
      PaydaysPage(store: store, s: S('ar'), today: DateTime(2026, 12, 20)),
    );
    // The sweep first, so a failure names the strings. The targeted line
    // second, because a sweep that finds nothing is also what a sweep over an
    // empty tree finds.
    expectNoLatinDigits(tester, 'the paydays screen');
    expect(find.textContaining('تبدأ في اليوم ٢٥'), findsOneWidget);
  });

  testWidgets('the period screen writes every figure in Arabic-Indic digits', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    await store.setPaySchedule(const PaySchedule.monthly(25));
    await store.setBills([
      const Bill(
        id: 'phone',
        nameEn: 'Phone',
        nameAr: 'الهاتف',
        categoryId: 'home',
        cents: 4500,
        dayOfMonth: 5,
      ),
    ]);
    await pump(tester, PeriodTab(store: store, s: S('ar')));
    expectNoLatinDigits(tester, 'the period screen');
    expect(find.textContaining('تبدأ في اليوم ٢٥'), findsOneWidget);
  });
}
