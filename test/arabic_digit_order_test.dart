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

/// A figure run has to reach the screen in the order it is written, not only
/// in the right alphabet.
///
/// The digits sweep beside this one reads the plain text, so it can tell Latin
/// figures from Arabic-Indic ones and nothing else. A run drawn backwards has
/// the right characters in the right string and still reads wrong on the
/// screen: inside an Arabic line the run is laid out left to right while the
/// words run right to left, and a mark or a direction slip inside the run flips
/// it. So this reads the drawn line: the digits sorted by where they land have
/// to spell the same number they spell in the string.
void main() {
  final isDigit = RegExp(r'[\u0660-\u0669]');
  // A mark between two digits is still one number, and is exactly how a run
  // gets pulled apart and drawn backwards, so the run is measured across it.
  final isMark = RegExp('[\u200E\u200F\u061C]');

  /// The figure runs in [text] whose drawn order is the reverse of the written
  /// order, as "written -> drawn" pairs. Empty means every run reads forwards.
  List<String> backwardsRuns(RenderParagraph rp) {
    final text = rp.text.toPlainText();
    final bad = <String>[];
    var i = 0;
    while (i < text.length) {
      if (!isDigit.hasMatch(text[i])) {
        i++;
        continue;
      }
      final digits = <int>[];
      final written = StringBuffer();
      while (i < text.length &&
          (isDigit.hasMatch(text[i]) || isMark.hasMatch(text[i]))) {
        if (isDigit.hasMatch(text[i])) {
          digits.add(i);
          written.write(text[i]);
        }
        i++;
      }
      if (digits.length < 2) continue;
      final placed = [
        for (final d in digits)
          (
            rp.getBoxesForSelection(
                TextSelection(baseOffset: d, extentOffset: d + 1)),
            d,
          )
      ].where((p) => p.$1.isNotEmpty).toList()
        ..sort((a, b) => a.$1.first.left.compareTo(b.$1.first.left));
      if (placed.length != digits.length) continue;
      final drawn = placed.map((p) => text[p.$2]).join();
      if (drawn != written.toString()) bad.add('$written -> $drawn');
    }
    return bad;
  }

  /// Every run on screen, and how many were measured so a sweep that looked at
  /// nothing cannot pass.
  (List<String>, int) sweep(WidgetTester tester) {
    final found = <String>[];
    var measured = 0;
    for (final e in find.byType(RichText).evaluate()) {
      final ro = e.renderObject;
      if (ro is! RenderParagraph) continue;
      final text = ro.text.toPlainText();
      measured += RegExp('[\u0660-\u0669][\u0660-\u0669\u200E\u200F\u061C]+')
          .allMatches(text)
          .where((m) => isDigit.allMatches(m[0]!).length > 1)
          .length;
      found.addAll(backwardsRuns(ro));
    }
    return (found, measured);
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

  testWidgets('the paydays screen draws its figures in order', (tester) async {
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
    final (bad, measured) = sweep(tester);
    expect(measured, greaterThan(0),
        reason: 'no figure run was measured on the paydays screen');
    expect(bad, isEmpty,
        reason: 'the paydays screen draws a number backwards: $bad');
    // The line the screen is built around, so the sweep has a named subject
    // and not only a count of runs.
    final line = find.textContaining('تبدأ في اليوم ٢٥');
    expect(line, findsOneWidget);
    final rp = tester.renderObject<RenderParagraph>(
      find.descendant(of: line, matching: find.byType(RichText)),
    );
    expect(backwardsRuns(rp), isEmpty,
        reason: 'the payday line draws ٢٥ backwards: ${backwardsRuns(rp)}');
  });

  testWidgets('the period screen draws its figures in order', (tester) async {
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
    final (bad, measured) = sweep(tester);
    expect(measured, greaterThan(0),
        reason: 'no figure run was measured on the period screen');
    expect(bad, isEmpty,
        reason: 'the period screen draws a number backwards: $bad');
  });
}
