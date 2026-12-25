import 'period.dart';

/// How the person is paid: on a day of the month, or every 28 days from a date.
///
/// This is arithmetic over dates and nothing else. It never re-dates a pay
/// period and never moves a bill; it answers two questions, how many paydays
/// fall inside a period and which paydays are coming next.
enum PayCycle { monthly, fourWeekly }

class PaySchedule {
  const PaySchedule({
    required this.cycle,
    this.dayOfMonth = 1,
    this.anchor,
  });

  const PaySchedule.monthly(int day)
    : cycle = PayCycle.monthly,
      dayOfMonth = day,
      anchor = null;

  const PaySchedule.fourWeekly(DateTime start)
    : cycle = PayCycle.fourWeekly,
      dayOfMonth = 1,
      anchor = start;

  final PayCycle cycle;

  /// The day of the month, 1 to 31, clamped to the length of each month.
  final int dayOfMonth;

  /// The first payday of a four-weekly cycle.
  final DateTime? anchor;

  /// The payday on or after [from], never before the schedule starts.
  DateTime nextOnOrAfter(DateTime from) {
    final day = DateTime(from.year, from.month, from.day);
    if (cycle == PayCycle.monthly) {
      final thisMonth = _clamped(day.year, day.month, dayOfMonth);
      if (!thisMonth.isBefore(day)) return thisMonth;
      return _clamped(day.year, day.month + 1, dayOfMonth);
    }
    final start = _dateOnly(anchor ?? day);
    if (day.isBefore(start)) return start;
    final days = day.difference(start).inDays;
    final steps = (days / 28).floor();
    var candidate = start.add(Duration(days: steps * 28));
    while (candidate.isBefore(day)) {
      candidate = candidate.add(const Duration(days: 28));
    }
    return candidate;
  }

  /// Every payday in the half-open window [start, end), earliest first.
  List<DateTime> paydaysBetween(DateTime start, DateTime end) {
    final out = <DateTime>[];
    var cursor = nextOnOrAfter(start);
    var guard = 0;
    while (cursor.isBefore(end) && guard < 40) {
      out.add(cursor);
      cursor = nextOnOrAfter(cursor.add(const Duration(days: 1)));
      guard++;
    }
    return out;
  }

  /// The paydays coming next, [count] of them, from [from] onward.
  List<DateTime> nextPaydays(DateTime from, {int count = 4}) {
    final out = <DateTime>[];
    var cursor = nextOnOrAfter(from);
    for (var i = 0; i < count; i++) {
      out.add(cursor);
      cursor = nextOnOrAfter(cursor.add(const Duration(days: 1)));
    }
    return out;
  }

  Map<String, Object?> toJson() => {
    'cycle': cycle.name,
    'day': dayOfMonth,
    'anchor': anchor?.toIso8601String(),
  };

  static PaySchedule fromJson(Map<String, Object?> json) {
    final cycle = PayCycle.values.byName(json['cycle'] as String);
    return PaySchedule(
      cycle: cycle,
      dayOfMonth: (json['day'] as int?) ?? 1,
      anchor: DateTime.tryParse((json['anchor'] as String?) ?? ''),
    );
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _clamped(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, last));
  }
}

/// The frame the schedule implies: a day of the month, or 28 days from the
/// anchor. A four-weekly schedule with no anchor cannot be walked, so it falls
/// back to the day of the month rather than inventing a start.
PeriodFrame frameFor(PaySchedule schedule) {
  final anchor = schedule.anchor;
  if (schedule.cycle == PayCycle.fourWeekly && anchor != null) {
    return FourWeeklyFrame(anchor);
  }
  return MonthlyFrame(schedule.dayOfMonth);
}

/// The frame for a store that changed how it is paid on [changedOn]: the
/// previous schedule's frame before that date, the current one from it.
///
/// The boundary is the first period start the new schedule produces on or after
/// the change, so the two frames meet without a gap and without overlapping.
PeriodFrame frameForSwitch({
  required PaySchedule previous,
  required PaySchedule current,
  required DateTime changedOn,
}) {
  final after = frameFor(current);
  final boundary = after.startOf(changedOn);
  return SwitchedFrame(
    before: frameFor(previous),
    after: after,
    boundary: boundary,
  );
}

/// The frame for a history of schedules: one era per schedule, each in force
/// from the first period start it produces after it was chosen.
PeriodFrame frameForHistory(List<PaySchedule> schedules, List<DateTime?> since) {
  assert(schedules.length == since.length && schedules.isNotEmpty);
  if (schedules.length == 1) return frameFor(schedules.first);
  final frames = <PeriodFrame>[];
  final boundaries = <DateTime>[];
  for (var i = 0; i < schedules.length; i++) {
    final f = frameFor(schedules[i]);
    frames.add(f);
    final from = since[i];
    if (i == 0) continue;
    // An era starts at the period start of its own frame that contains the day
    // it was chosen - which can be up to 27 days before that day, because that
    // is when the period the person is actually living through began - and never
    // before the era it follows: switching back to a shorter cycle can produce a
    // start earlier than the previous boundary, and taking it would hand two
    // eras the same date.
    var boundary = f.startOf(from ?? DateTime(1970));
    if (boundaries.isNotEmpty) {
      var guard = 0;
      while (boundary.isBefore(boundaries.last) && guard < 600) {
        boundary = f.next(boundary);
        guard++;
      }
    }
    boundaries.add(boundary);
  }
  // The schedule chosen last owns the day it was chosen. Without this the guard
  // above can push the final boundary past today: two switches on one day,
  // ending on a cycle whose current period began before the previous boundary,
  // gave 24 December, 25 December and 21 January, so for four weeks the app was
  // governed by the second-to-last schedule while showing the last one as
  // chosen - a person on a four-weekly cycle told they were monthly. When that
  // would happen the guard yields: every boundary after the last era's own start
  // collapses onto it, and the eras in between are eras of no length, which is
  // what a second switch on the same day is.
  final chosenOn = since.last;
  if (boundaries.isNotEmpty && chosenOn != null) {
    final own = frames.last.startOf(chosenOn);
    for (var j = boundaries.length - 1; j >= 0 && boundaries[j].isAfter(own); j--) {
      boundaries[j] = own;
    }
  }
  return SegmentFrame(frames, boundaries);
}

/// A bill and the date it falls due, for the payday view.
class GapBill {
  const GapBill(this.bill, this.due);
  final Bill bill;
  final DateTime due;
}

/// Every bill that falls due in the half-open window [from, to), earliest
/// first, by its real date rather than by any period.
///
/// The payday view reads bills through this and nothing else, so it cannot
/// disagree with the period screen about when a bill is due.
List<GapBill> billsBetween(DateTime from, DateTime to, List<Bill> bills) {
  final out = <GapBill>[];
  for (final bill in bills) {
    final day = bill.dayOfMonth.clamp(1, 31);
    // Walk the months the window touches, because a window of a few weeks can
    // span two of them.
    for (var offset = 0; offset <= 2; offset++) {
      final month = DateTime(from.year, from.month + offset, 1);
      final last = DateTime(month.year, month.month + 1, 0).day;
      final due = DateTime(month.year, month.month, day.clamp(1, last));
      if (due.isBefore(from) || !due.isBefore(to)) continue;
      out.add(GapBill(bill, due));
    }
  }
  out.sort((a, b) => a.due.compareTo(b.due));
  return out;
}
