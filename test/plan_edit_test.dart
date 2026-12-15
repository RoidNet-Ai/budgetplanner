import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/main.dart';

/// The period screen edits the plan of the period it is showing. Before plans
/// belonged to periods, the dialog wrote one number per category and every
/// period changed at once.
void main() {
  testWidgets('editing a plan writes the period on screen', (tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'en', 'payday': 1});
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();

    final currentStart = periodStart(DateTime.now(), store.paydayDay);
    final olderStart = periodStart(
      DateTime(currentStart.year, currentStart.month - 1, currentStart.day),
      store.paydayDay,
    );

    await tester.tap(find.text('Budget'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous period'));
    await tester.pumpAndSettle();

    final line = find.text('Home and bills');
    await tester.scrollUntilVisible(line, 300);
    await tester.tap(line);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final book = store.plans;
    expect(
      book.byPeriod[PlanBook.keyFor('home', olderStart)],
      50000,
      reason: 'the plan was not written against the period on screen',
    );
    expect(
      book.byPeriod[PlanBook.keyFor('home', currentStart)],
      isNot(50000),
      reason: 'the plan leaked into the period the person was not looking at',
    );
    // And the line on screen now reads the number just typed.
    expect(find.text('Plan 500.00'), findsOneWidget);
  });
}
