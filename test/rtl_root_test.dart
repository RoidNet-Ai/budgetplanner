import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';
import 'package:budgetplanner/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Direction is set once, at the app root, above the Navigator. A wrapper
/// inside the home screen only covered that Scaffold, so every pushed page and
/// every dialog above it laid an Arabic screen out left to right.
///
/// These read the direction of the text the person actually sees, through the
/// Directionality in scope at that widget, rather than looking for a wrapper.
void main() {
  Future<Store> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('a pushed page inherits the app direction', (tester) async {
    final store = await open(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(
        builder: (_) => PaydaysPage(store: store, s: S('ar'), today: DateTime.now()),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.text(S('ar').t('paydays_view_title'));
    expect(title, findsOneWidget);
    expect(
      Directionality.of(tester.element(title)),
      TextDirection.rtl,
      reason: 'the pushed paydays page fell back to left to right',
    );
  });

  testWidgets('a dialog inherits the app direction', (tester) async {
    await open(tester);
    final add = find.text(S('ar').t('add_expense'));
    await tester.scrollUntilVisible(add, 400);
    await tester.tap(add);
    await tester.pumpAndSettle();
    final label = find.text(S('ar').t('add_expense_amount'));
    expect(label, findsOneWidget);
    expect(
      Directionality.of(tester.element(label)),
      TextDirection.rtl,
      reason: 'the add-expense sheet fell back to left to right',
    );
  });

  testWidgets('changing the language changes the direction everywhere', (
    tester,
  ) async {
    final store = await open(tester);
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.text(localeNames['en']!));
    await tester.pumpAndSettle();
    expect(store.locale, 'en');
    // The root rebuilt with the new language, so the screen the person is
    // looking at is left to right without a restart.
    final heading = find.text(S('en').t('language'));
    expect(heading, findsOneWidget);
    expect(Directionality.of(tester.element(heading)), TextDirection.ltr);
    // And a page pushed afterwards is left to right too.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(
        builder: (_) => PaydaysPage(store: store, s: S('en'), today: DateTime.now()),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.text(S('en').t('paydays_view_title'));
    expect(Directionality.of(tester.element(title)), TextDirection.ltr);
  });
}
