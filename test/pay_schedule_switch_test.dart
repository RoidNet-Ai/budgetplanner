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
    expect(switched, isA<SegmentFrame>());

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
    final boundary = (switched as SegmentFrame).boundaries.single;
    expect(boundary, frameFor(store.paySchedule).startOf(DateTime.now()));
    expect(switched.previous(boundary), monthly.startOf(addDays(boundary, -1)));
    expect(switched.next(switched.previous(boundary)), boundary);
    expect(switched.startOf(boundary), boundary);
    expect(switched.next(boundary).difference(boundary).inDays, 28);
  });

  // Deterministic on purpose: the two tests above read DateTime.now(), and one
  // of them went red on 25 December simply because December rolled out of the
  // payday window. These two pin the day instead.
  test('the schedule chosen last owns the day it was chosen', () {
    final monthly = const PaySchedule.monthly(25);
    final four = PaySchedule.fourWeekly(DateTime(2026, 10, 29));
    final day = DateTime(2026, 12, 25);

    // Two switches on one day: monthly, four-weekly, monthly, four-weekly.
    final frame = frameForHistory(
      [monthly, four, monthly, four],
      [null, day, day, day],
    );

    // The last choice is in force today. Before this was fixed the guard pushed
    // its boundary to 21 January and today was read by the monthly era, so the
    // app said the period started on the 25th while the person was on a
    // four-weekly cycle whose period began on the 24th.
    expect(
      frame.startOf(day),
      frameFor(four).startOf(day),
      reason: 'the era in force today is the one chosen last',
    );
    expect(frame.startOf(day), DateTime(2026, 12, 24));
  });

  test('a single switch still reports the true start of the period', () {
    final monthly = const PaySchedule.monthly(25);
    final four = PaySchedule.fourWeekly(DateTime(2026, 10, 29));
    final day = DateTime(2026, 12, 25);
    final frame = frameForHistory([monthly, four], [null, day]);

    // The four-weekly period containing today began on the last real payday.
    expect(frame.startOf(day), DateTime(2026, 12, 24));
    // A date from before the switch is still read by the monthly frame.
    expect(frame.startOf(DateTime(2026, 11, 1)), DateTime(2026, 10, 25));
  });

  test('switching twice keeps three eras, each reading its own dates', () async {
    // What a curious person does in the first five minutes: monthly, then
    // four-weekly, then back to monthly. Each era must still be read by the
    // frame that was in force then, or the first era's periods get re-dated by
    // the last frame chosen.
    SharedPreferences.setMockInitialValues({'locale': 'en', 'payday': 25});
    final store = await Store.open();
    final monthly = frameFor(const PaySchedule.monthly(25));

    final now = DateTime.now();
    final firstEraDate = monthly.previous(monthly.previous(monthly.startOf(now)));

    await store.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));
    final fourWeekly = frameFor(store.paySchedule);
    await store.setPaySchedule(const PaySchedule.monthly(25));
    await store.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));

    final frame = store.frame;
    expect(frame, isA<SegmentFrame>());
    final segments = frame as SegmentFrame;
    expect(segments.frames.length, 4, reason: 'monthly, four-weekly, monthly, four-weekly');
    expect(segments.boundaries.length, 3);
    // Boundaries never go backwards. Two switches on the same day give two
    // eras that start together, which is an era of no length rather than a
    // period nobody owns.
    for (var i = 1; i < segments.boundaries.length; i++) {
      expect(
        segments.boundaries[i].isBefore(segments.boundaries[i - 1]),
        isFalse,
      );
    }
    // A date from the first era is read by the monthly frame.
    expect(frame.startOf(firstEraDate), monthly.startOf(firstEraDate));
    // A date in the last era is read by the four-weekly frame.
    expect(
      frame.startOf(now),
      fourWeekly.startOf(now),
      reason: 'the era in force today is the four-weekly one',
    );
    // Every boundary is a period start of its own era, and the period before
    // each ends exactly where it begins: no gap, no overlap, no orphan period.
    for (var i = 0; i < segments.boundaries.length; i++) {
      final boundary = segments.boundaries[i];
      expect(frame.startOf(boundary), boundary, reason: 'boundary $i');
      final before = frame.previous(boundary);
      expect(before.isBefore(boundary), isTrue);
      expect(frame.next(before), boundary, reason: 'gap before boundary $i');
    }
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
    expect(reopened.frame, isA<SegmentFrame>());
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
