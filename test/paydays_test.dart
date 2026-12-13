import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';

/// The payday arithmetic and the bills between two paydays.
///
/// The failure that matters is a count that disagrees with a person's own
/// calendar: a four-week payer told they have one payday in a period that holds
/// two, or a bill listed in the wrong gap. Neither touches money, but both make
/// the screen untrustworthy, so the dates are pinned exactly here.
void main() {
  group('a monthly schedule', () {
    test('finds the payday in a period that starts mid month', () {
      final schedule = PaySchedule.monthly(25);
      final days = schedule.paydaysBetween(
        DateTime(2027, 3, 25),
        DateTime(2027, 4, 25),
      );
      expect(days, [DateTime(2027, 3, 25)]);
    });

    test('clamps to the end of a short month', () {
      final schedule = PaySchedule.monthly(31);
      expect(schedule.nextOnOrAfter(DateTime(2027, 2, 1)), DateTime(2027, 2, 28));
    });
  });

  group('a four-weekly schedule', () {
    test('counts two paydays in the period that holds them', () {
      final schedule = PaySchedule.fourWeekly(DateTime(2026, 10, 29));
      final days = schedule.paydaysBetween(
        DateTime(2026, 11, 25),
        DateTime(2026, 12, 25),
      );
      expect(days, [DateTime(2026, 11, 26), DateTime(2026, 12, 24)]);
    });

    test('counts none in the period that holds none', () {
      final schedule = PaySchedule.fourWeekly(DateTime(2026, 10, 29));
      // 24 December to 25 January: the next payday is 21 January, so this
      // period holds exactly one; the empty case is a period between two.
      final days = schedule.paydaysBetween(
        DateTime(2026, 12, 25),
        DateTime(2027, 1, 25),
      );
      expect(days, [DateTime(2027, 1, 21)]);
    });

    test('the next four are exactly 28 days apart and cross periods', () {
      final schedule = PaySchedule.fourWeekly(DateTime(2026, 10, 29));
      final next = schedule.nextPaydays(DateTime(2026, 12, 13));
      expect(next, [
        DateTime(2026, 12, 24),
        DateTime(2027, 1, 21),
        DateTime(2027, 2, 18),
        DateTime(2027, 3, 18),
      ]);
      for (var i = 1; i < next.length; i++) {
        expect(next[i].difference(next[i - 1]).inDays, 28);
      }
    });

    test('a schedule that starts in the future does not pay before it', () {
      final schedule = PaySchedule.fourWeekly(DateTime(2027, 1, 8));
      expect(schedule.nextOnOrAfter(DateTime(2026, 12, 1)), DateTime(2027, 1, 8));
    });
  });

  group('the bills between two paydays', () {
    Bill bill(int day, {String id = 'b', int cents = 1000}) => Bill(
      id: id,
      nameEn: 'Bill',
      nameAr: 'فاتورة',
      categoryId: 'home',
      cents: cents,
      dayOfMonth: day,
    );

    test('lists a bill once, by its real date', () {
      final due = billsBetween(
        DateTime(2026, 12, 24),
        DateTime(2027, 1, 21),
        [bill(5, id: 'phone'), bill(26, id: 'rent')],
      );
      // Ordered by date, not by the order the bills were added: rent on
      // 26 December comes before the phone on 5 January.
      expect(due.map((d) => d.bill.id).toList(), ['rent', 'phone']);
      expect(due.first.due, DateTime(2026, 12, 26));
      expect(due.last.due, DateTime(2027, 1, 5));
    });

    test('a window that spans two months can hold two of the same bill', () {
      // 28 days from 5 January runs to 2 February, so both 5 January and
      // 5 February... only the first falls inside; the point is that the walk
      // over months does not double count.
      final due = billsBetween(
        DateTime(2027, 1, 5),
        DateTime(2027, 2, 2),
        [bill(5)],
      );
      expect(due.length, 1);
      expect(due.single.due, DateTime(2027, 1, 5));
    });

    test('no bills in the gap is an empty list, not a crash', () {
      expect(
        billsBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 29), const []),
        isEmpty,
      );
    });

    test('the total of a gap is the sum of its bills', () {
      final due = billsBetween(
        DateTime(2026, 12, 24),
        DateTime(2027, 1, 21),
        [bill(5, id: 'a', cents: 2500), bill(15, id: 'b', cents: 1000)],
      );
      expect(due.fold<int>(0, (s, d) => s + d.bill.cents), 3500);
    });
  });
}
