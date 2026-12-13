import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';

/// A person paid every four weeks has a period that starts on a payday and is
/// exactly 28 days long. It does not line up with a month, and it does not line
/// up with a year either: 365 days is thirteen 28-day periods plus one day.
void main() {
  final anchor = DateTime(2026, 10, 29);

  test('a four-weekly period is 28 days and starts on a payday', () {
    final f = FourWeeklyFrame(anchor);
    final start = f.startOf(DateTime(2026, 12, 13));
    expect(start, DateTime(2026, 11, 26));
    expect(f.next(start), DateTime(2026, 12, 24));
    expect(f.next(start).difference(start).inDays, 28);
    expect(f.previous(start), DateTime(2026, 10, 29));
  });

  test('every day of the year falls in exactly one period, with no gap', () {
    final f = FourWeeklyFrame(anchor);
    // Walk a full year from the anchor, one day at a time, and count the
    // periods the days land in. A gap or an overlap shows up as a day whose
    // start is not the one the previous day had, or a period that is not 28.
    var day = anchor;
    var periods = 0;
    var previousStart = f.startOf(day);
    expect(previousStart, anchor);
    for (var i = 0; i < 365; i++) {
      final start = f.startOf(day);
      if (start != previousStart) {
        // A new period: it must begin exactly 28 days after the last one.
        expect(
          start.difference(previousStart).inDays,
          28,
          reason: 'a period boundary at $day is not 28 days after the last',
        );
        periods++;
        previousStart = start;
      }
      day = addDays(day, 1);
    }
    // Thirteen periods start in the year after the anchor, not twelve: the
    // thirteenth begins on day 336 and runs past the anniversary.
    expect(periods, 13);
  });

  test('an anchor two years back still puts today in exactly one period', () {
    final f = FourWeeklyFrame(DateTime(2024, 11, 7));
    final today = DateTime(2026, 12, 13);
    final start = f.startOf(today);
    expect(start.isAfter(today), isFalse, reason: 'the period starts after today');
    expect(
      f.next(start).isAfter(today),
      isTrue,
      reason: 'the period ends before today',
    );
    // Exactly one: the period before this one has already ended, and the next
    // one has not begun.
    expect(f.next(f.previous(start)), start);
    expect(f.next(start).isAfter(today), isTrue);
    expect(f.previous(start).isAfter(today), isFalse);
    expect(f.previous(start), isNot(start));
  });

  test('a monthly frame is the old arithmetic exactly', () {
    // The monthly case must not move by a hair, or every existing store's
    // numbers change with this commit.
    final f = MonthlyFrame(25);
    for (final day in [
      DateTime(2026, 1, 1),
      DateTime(2026, 2, 25),
      DateTime(2026, 3, 24),
      DateTime(2026, 12, 31),
    ]) {
      expect(f.startOf(day), periodStart(day, 25));
      expect(f.next(f.startOf(day)), periodEnd(f.startOf(day), 25));
      expect(
        f.previous(f.startOf(day)),
        periodStart(DateTime(day.year, day.month - 1, day.day), 25),
      );
    }
  });

  test('the schedule picks the frame', () {
    expect(
      frameFor(PaySchedule.fourWeekly(anchor)),
      isA<FourWeeklyFrame>(),
    );
    expect(frameFor(const PaySchedule.monthly(25)), isA<MonthlyFrame>());
    // A four-weekly schedule with no anchor cannot be walked; it falls back to
    // the day of the month rather than inventing a start.
    expect(
      frameFor(const PaySchedule(cycle: PayCycle.fourWeekly)),
      isA<MonthlyFrame>(),
    );
  });
}
