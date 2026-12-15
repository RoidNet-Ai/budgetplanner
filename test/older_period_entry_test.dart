import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A spend recorded while an older period is open belongs to that period.
///
/// The history card opens a past period, and the record-spending button stayed
/// on screen, but every entry was dated today. A person reviewing November and
/// logging a forgotten shop moved that shop into December, and the November
/// period they were looking at did not change at all.
void main() {
  testWidgets('spending recorded in an older period lands in that period', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();

    final currentStart = periodStart(DateTime.now(), store.paydayDay);

    await tester.tap(find.text('Budget'));
    await tester.pumpAndSettle();
    // Step back one period, the way the history card does.
    await tester.tap(find.byTooltip('Previous period'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Record spending'), 400);
    await tester.tap(find.text('Record spending'));
    await tester.pumpAndSettle();

    // The sheet states the date before the entry is saved.
    expect(find.textContaining('Recorded on'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('add-expense-amount')),
      '12.50',
    );
    await tester.tap(find.byKey(const ValueKey('add-expense-next')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('add-expense-category-home')),
    );
    await tester.pumpAndSettle();

    final entry = store.entries.single;
    expect(entry.cents, 1250);
    expect(
      entry.date.isBefore(currentStart),
      isTrue,
      reason: 'the entry was dated ${entry.date}, in the period that holds today',
    );
    expect(
      periodStart(entry.date, store.paydayDay).isBefore(currentStart),
      isTrue,
      reason: 'the entry does not sit in the period that was on screen',
    );
  });
}
