import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';

/// Changing how you are paid must not rewrite the periods you have lived
/// through. The frame before the switch keeps governing those dates, the new
/// frame starts at the first period it produces, and the two meet without a gap.
void main() {
  test('a switch keeps the old periods and starts the new frame cleanly', () async {
    SharedPreferences.setMockInitialValues({'locale': 'en', 'payday': 25});
    final store = await Store.open();
    final monthly = frameFor(const PaySchedule.monthly(25));

    // Six months of history under the monthly schedule.
    final now = DateTime.now();
    final oldStart = monthly.startOf(now);
    final historyStart = monthly.previous(monthly.previous(oldStart));

    await store.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));
    final switched = store.frame;
    expect(switched, isA<SwitchedFrame>());

    // A period that ended before the switch reads exactly as it did.
    for (final date in [
      historyStart,
      addDays(historyStart, 3),
      monthly.previous(oldStart),
    ]) {
      expect(
        switched.startOf(date),
        monthly.startOf(date),
        reason: 'a past period moved when the schedule changed: $date',
      );
    }

    // The boundary is a period start of the new frame, and the period before it
    // ends exactly where it begins: no gap, no overlap.
    final boundary = (switched as SwitchedFrame).boundary;
    expect(boundary, frameFor(store.paySchedule).startOf(DateTime.now()));
    expect(switched.previous(boundary), monthly.startOf(addDays(boundary, -1)));
    expect(switched.next(switched.previous(boundary)), boundary);
    expect(switched.startOf(boundary), boundary);
    expect(switched.next(boundary).difference(boundary).inDays, 28);
  });

  test('the schedule and the switch survive a reopen', () async {
    SharedPreferences.setMockInitialValues({'locale': 'en', 'payday': 25});
    final first = await Store.open();
    await first.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));
    final switchedAt = first.payScheduleChangedOn;
    expect(switchedAt, isNotNull);

    final reopened = await Store.open();
    expect(reopened.paySchedule.cycle, PayCycle.fourWeekly);
    expect(reopened.paySchedule.anchor, DateTime(2026, 10, 29));
    expect(reopened.payScheduleChangedOn, switchedAt);
    expect(reopened.frame, isA<SwitchedFrame>());
  });

  testWidgets('the paydays page offers both cycles and stores the choice', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'locale': 'en', 'payday': 25});
    final store = await Store.open();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PaydaysPage(store: store, s: S('en'), today: DateTime.now()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cycle-monthly')), findsOneWidget);
    expect(find.byKey(const ValueKey('cycle-four-weekly')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cycle-monthly')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('payday-day-field')), '12');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Written where the rest of the plan lives, so it is still there next time.
    final reopened = await Store.open();
    expect(reopened.paySchedule.dayOfMonth, 12);
  });
}
