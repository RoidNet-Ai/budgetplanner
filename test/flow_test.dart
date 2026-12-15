import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('calculator defaults, percent edit, bad sum, language', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    // The app opens on Today. The calculator is a section there.
    await tester.scrollUntilVisible(find.text('50/30/20 calculator'), 300);
    await tester.tap(find.text('50/30/20 calculator'));
    await tester.pumpAndSettle();
    // Default sample: 3000 split 50/30/20 -> 1,500.00 / 900.00 / 600.00, with
    // the grouping the locale writes.
    expect(find.text('Monthly income split'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
    await tester.pumpAndSettle();
    expect(find.text('1,500.00'), findsOneWidget);
    expect(find.text('900.00'), findsOneWidget);
    expect(find.text('600.00'), findsOneWidget);
    expect(find.text('3,000.00'), findsOneWidget); // sum row
    expect(find.text('7,200.00'), findsOneWidget); // yearly savings
    // Move 5 points from savings to wants: 1050.00 / 450.00.
    await tester.drag(find.byType(ListView).first, const Offset(0, 2800));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('input2')), '35');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('input3')), '15');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
    await tester.pumpAndSettle();
    expect(find.text('1,050.00'), findsOneWidget);
    expect(find.text('450.00'), findsOneWidget);
    expect(find.text('5,400.00'), findsOneWidget); // yearly savings
    // Sum no longer 100 -> guidance instead of results.
    await tester.drag(find.byType(ListView).first, const Offset(0, 2800));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('input3')), '14');
    await tester.pumpAndSettle();
    expect(
      find.text(
        'The three percents must sum to exactly 100. Adjust one of them.',
      ),
      findsOneWidget,
    );
    expect(find.text('1,050.00'), findsNothing);
    // Restore and switch language.
    await tester.enterText(find.byKey(const ValueKey('input3')), '15');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(localeNames['ar']!));
    await tester.pumpAndSettle();
    expect(find.text(S('ar').t('app_name')), findsOneWidget);
    await tester.tap(find.text(S('ar').t('tab_today')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(S('ar').t('section_calc')), 300);
    await tester.tap(find.text(S('ar').t('section_calc')));
    await tester.pumpAndSettle();
    expect(find.text('تقسيم الدخل الشهري'), findsOneWidget);
  });
}
