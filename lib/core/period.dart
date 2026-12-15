/// Payday-to-payday budgeting: a period that starts on the day money arrives,
/// categories that carry a planned amount, and the arithmetic that answers
/// "how much is left in this category this period".
///
/// Everything is integer hundredths of the currency, like budget_math.dart, so
/// no float ever touches a balance.
///
/// The two rules that decide the numbers, taken from how the envelope apps
/// describe their own behaviour:
///
/// * A positive balance at the end of a period carries into the next one. That
///   is the point of an envelope: money you did not spend is still there.
/// * A negative balance carries too, but it is marked overspent, because this
///   app has no accounts to borrow from and hiding the hole would be a lie.
///   YNAB zeroes cash overspending at rollover because the money came out of an
///   account it can see; here the hole is the only record of it.
library;

/// Where periods begin and end.
///
/// A monthly period starts on a day of the month; a person paid every four weeks
/// has a period that starts on a payday and is exactly 28 days long, so it does
/// not line up with months at all. Everything that needs a boundary asks a
/// frame instead of assuming a day of the month.
abstract class PeriodFrame {
  /// The start of the period that contains [date].
  DateTime startOf(DateTime date);

  /// The start of the period after the one that starts at [start].
  DateTime next(DateTime start);

  /// The start of the period before the one that starts at [start].
  DateTime previous(DateTime start);
}

/// Days added on the calendar, not on the clock: adding a Duration across a
/// daylight-saving change can land at 23:00 the day before.
DateTime addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

class MonthlyFrame implements PeriodFrame {
  const MonthlyFrame(this.paydayDay);
  final int paydayDay;

  @override
  DateTime startOf(DateTime date) => periodStart(date, paydayDay);

  @override
  DateTime next(DateTime start) => periodEnd(start, paydayDay);

  @override
  DateTime previous(DateTime start) => periodStart(
    DateTime(start.year, start.month - 1, start.day),
    paydayDay,
  );
}

/// A period of exactly 28 days, counted from a payday the person gave.
class FourWeeklyFrame implements PeriodFrame {
  const FourWeeklyFrame(this.anchor);

  /// The first payday of the cycle, as a date.
  final DateTime anchor;

  DateTime get _first => DateTime(anchor.year, anchor.month, anchor.day);

  @override
  DateTime startOf(DateTime date) {
    final first = _first;
    final day = DateTime(date.year, date.month, date.day);
    final steps = day.difference(first).inDays ~/ 28;
    var start = addDays(first, steps * 28);
    // Integer division truncates toward zero, so a date before the anchor needs
    // the walk back done explicitly rather than trusted to the division.
    while (start.isAfter(day)) {
      start = addDays(start, -28);
    }
    while (!addDays(start, 28).isAfter(day)) {
      start = addDays(start, 28);
    }
    return start;
  }

  @override
  DateTime next(DateTime start) => addDays(start, 28);

  @override
  DateTime previous(DateTime start) => addDays(start, -28);
}

/// A frame that changed on a date: the old one before the boundary, the new one
/// from it.
///
/// Changing how you are paid must not rewrite the periods you have already
/// lived through. The boundary is the first period start of the new frame, so
/// the two frames meet exactly: no gap, no overlap, and every period before it
/// still reads the dates it was recorded with.
class SwitchedFrame implements PeriodFrame {
  const SwitchedFrame({
    required this.before,
    required this.after,
    required this.boundary,
  });

  final PeriodFrame before;
  final PeriodFrame after;

  /// The first period start under [after].
  final DateTime boundary;

  @override
  DateTime startOf(DateTime date) =>
      date.isBefore(boundary) ? before.startOf(date) : after.startOf(date);

  @override
  DateTime next(DateTime start) {
    if (start.isBefore(boundary)) {
      final candidate = before.next(start);
      return candidate.isBefore(boundary) ? candidate : boundary;
    }
    return after.next(start);
  }

  @override
  DateTime previous(DateTime start) {
    if (start.isAfter(boundary)) {
      final candidate = after.previous(start);
      return candidate.isBefore(boundary) ? boundary : candidate;
    }
    if (start == boundary) {
      return before.startOf(addDays(boundary, -1));
    }
    return before.previous(start);
  }
}

/// A frame assembled from a history of frames, each in force from its own
/// boundary.
///
/// Two switches are not one: a person who goes monthly to four-weekly and back
/// again has three eras, and each date has to be read by the frame that was in
/// force when it happened. Composing two frames would hand the first era to the
/// second one's shape and re-date periods that were recorded under the first.
class SegmentFrame implements PeriodFrame {
  const SegmentFrame(this.frames, this.boundaries);

  /// One frame per era, oldest first.
  final List<PeriodFrame> frames;

  /// Ascending, one fewer than [frames]: the first period start of each era
  /// after the first.
  final List<DateTime> boundaries;

  int indexFor(DateTime date) {
    for (var i = boundaries.length - 1; i >= 0; i--) {
      if (!date.isBefore(boundaries[i])) return i + 1;
    }
    return 0;
  }

  @override
  DateTime startOf(DateTime date) => frames[indexFor(date)].startOf(date);

  @override
  DateTime next(DateTime start) {
    final i = indexFor(start);
    final candidate = frames[i].next(start);
    if (i < boundaries.length && candidate.isAfter(boundaries[i])) {
      return boundaries[i];
    }
    return candidate;
  }

  @override
  DateTime previous(DateTime start) {
    final i = indexFor(start);
    if (i > 0 && start == boundaries[i - 1]) {
      // The era before this one ends on the day before its boundary.
      return frames[i - 1].startOf(addDays(start, -1));
    }
    final candidate = frames[i].previous(start);
    if (i > 0 && candidate.isBefore(boundaries[i - 1])) {
      return boundaries[i - 1];
    }
    return candidate;
  }
}

/// The day of the month a pay period starts, 1 to 28.
///
/// Capped at 28 on purpose: a period that starts on the 29th, 30th or 31st has
/// no such day in February, and inventing one silently shifts every period that
/// follows. A person paid on the 30th picks 28 and gets a period that is two
/// days early in February, which is visible, rather than a period that moves.
int clampPayday(int day) => day.clamp(1, 28);

/// The start of the period that contains [date], given a payday day.
DateTime periodStart(DateTime date, int paydayDay) {
  final day = clampPayday(paydayDay);
  if (date.day >= day) {
    return DateTime(date.year, date.month, day);
  }
  return DateTime(date.year, date.month - 1, day);
}

/// The period after [start]: the next month on the same payday day.
DateTime periodEnd(DateTime start, int paydayDay) {
  final day = clampPayday(paydayDay);
  return DateTime(start.year, start.month + 1, day);
}

/// A category: the thing a person plans money for, in both languages.
class Category {
  const Category({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.plannedCents,
  });

  final String id;
  final String nameEn;
  final String nameAr;

  /// Planned for one period. Not a cap: spending past it is recorded.
  final int plannedCents;

  String name(String locale) => locale == 'ar' ? nameAr : nameEn;

  Category copyWith({int? plannedCents, String? nameEn, String? nameAr}) =>
      Category(
        id: id,
        nameEn: nameEn ?? this.nameEn,
        nameAr: nameAr ?? this.nameAr,
        plannedCents: plannedCents ?? this.plannedCents,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'en': nameEn,
    'ar': nameAr,
    'planned': plannedCents,
  };

  static Category fromJson(Map<String, Object?> json) => Category(
    id: json['id'] as String,
    nameEn: json['en'] as String,
    nameAr: json['ar'] as String,
    plannedCents: json['planned'] as int,
  );
}

/// What each category planned for each period.
///
/// A plan used to be one number per category, shared by every period, so a
/// person could not plan 900 this month and 700 the next without rewriting the
/// plan for every period they had ever had. A plan now belongs to a period.
///
/// A period with no plan of its own inherits the most recent one before it,
/// which is what makes a plan set once keep applying until it is changed, and
/// what makes the periods before the first plan keep reading the number they
/// were showing.
class PlanBook {
  const PlanBook(this.byPeriod);

  /// Keyed by [planKey]: category id and the first day of the period.
  final Map<String, int> byPeriod;

  static String keyFor(String categoryId, DateTime periodStart) =>
      '$categoryId@${periodStart.year}-'
      '${periodStart.month.toString().padLeft(2, '0')}-'
      '${periodStart.day.toString().padLeft(2, '0')}';

  /// The plan for [categoryId] in the period that starts at [periodStart]:
  /// its own if it has one, otherwise the most recent earlier one, otherwise
  /// [fallback].
  int planFor(
    String categoryId,
    DateTime periodStart, {
    required int fallback,
    required DateTime Function(DateTime) previousPeriod,
  }) {
    var cursor = periodStart;
    for (var step = 0; step < 600; step++) {
      final value = byPeriod[keyFor(categoryId, cursor)];
      if (value != null) return value;
      cursor = previousPeriod(cursor);
    }
    return fallback;
  }

  PlanBook withPlan(String categoryId, DateTime periodStart, int cents) =>
      PlanBook({...byPeriod, keyFor(categoryId, periodStart): cents});

  Map<String, Object?> toJson() => Map<String, Object?>.from(byPeriod);

  static PlanBook fromJson(Map<String, Object?> json) => PlanBook({
    for (final e in json.entries) e.key: (e.value as num).toInt(),
  });
}

/// Money spent in a category on a date.
class Entry {
  const Entry({
    required this.id,
    required this.categoryId,
    required this.cents,
    required this.date,
  });

  final String id;
  final String categoryId;
  final int cents;
  final DateTime date;

  Entry copyWith({String? categoryId, int? cents, DateTime? date}) => Entry(
    id: id,
    categoryId: categoryId ?? this.categoryId,
    cents: cents ?? this.cents,
    date: date ?? this.date,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'cat': categoryId,
    'cents': cents,
    'date': date.toIso8601String(),
  };

  static Entry fromJson(Map<String, Object?> json) => Entry(
    id: json['id'] as String,
    categoryId: json['cat'] as String,
    cents: json['cents'] as int,
    date: DateTime.parse(json['date'] as String),
  );
}

/// One category's line in one period.
class CategoryLine {
  const CategoryLine({
    required this.category,
    required this.plannedCents,
    required this.carriedCents,
    required this.spentCents,
  });

  final Category category;

  /// Planned for this period. It is the period's own plan when the person set
  /// one, otherwise the most recent plan before it.
  final int plannedCents;

  /// Balance carried in from the previous period, positive or negative.
  final int carriedCents;
  final int spentCents;

  /// What the category started this period with.
  int get startCents => carriedCents + plannedCents;

  /// What is left. Negative means the category is overspent.
  int get availableCents => startCents - spentCents;

  bool get overspent => availableCents < 0;
}

/// A whole period, ready to draw: the dates, the lines, and the totals.
class PeriodView {
  const PeriodView({
    required this.start,
    required this.end,
    required this.lines,
  });

  final DateTime start;
  final DateTime end;
  final List<CategoryLine> lines;

  int get plannedCents =>
      lines.fold(0, (sum, line) => sum + line.plannedCents);
  int get spentCents => lines.fold(0, (sum, line) => sum + line.spentCents);
  int get carriedCents => lines.fold(0, (sum, line) => sum + line.carriedCents);
  int get availableCents =>
      lines.fold(0, (sum, line) => sum + line.availableCents);
  int get overspentCount => lines.where((line) => line.overspent).length;

  /// How much of the planned money is still unspent, as a percentage of the
  /// planned amount, 0 when nothing is planned. Never above 100 and never below
  /// 0: the bar shows progress through the plan, and an overspent category is
  /// reported in words rather than by a bar that runs backwards.
  int get usedPercent {
    final planned = plannedCents;
    if (planned <= 0) return 0;
    final used = (100 * spentCents / planned).round();
    return used.clamp(0, 100);
  }
}

/// Builds the period that contains [anyDay], including what each category
/// carried in from the periods before it.
///
/// The carry is the sum of every earlier period's available amount for that
/// category, which is what makes this match the envelope model: the balance is
/// a running total, not a per-period snapshot.
PeriodView buildPeriod({
  required List<Category> categories,
  required List<Entry> entries,
  required int paydayDay,
  required DateTime anyDay,
  PlanBook? plans,
  PeriodFrame? frame,
}) {
  final f = frame ?? MonthlyFrame(paydayDay);
  final start = f.startOf(anyDay);
  final end = f.next(start);
  DateTime previous(DateTime d) => f.previous(d);
  int planAt(String categoryId, DateTime periodStartOf) =>
      plans?.planFor(
        categoryId,
        periodStartOf,
        fallback: _fallback(categories, categoryId),
        previousPeriod: previous,
      ) ??
      _fallback(categories, categoryId);

  final lines = <CategoryLine>[];
  for (final category in categories) {
    var carried = 0;
    for (final entry in entries) {
      if (entry.categoryId != category.id) continue;
      if (entry.date.isBefore(start)) {
        // Everything spent before this period eats into the carry.
        carried -= entry.cents;
      }
    }
    // Every earlier period that started before this one also planned money,
    // each at its own plan rather than at today's.
    for (final earlier in _earlierStarts(start, f, entries)) {
      carried += planAt(category.id, earlier);
    }

    final spent = entries
        .where(
          (e) =>
              e.categoryId == category.id &&
              !e.date.isBefore(start) &&
              e.date.isBefore(end),
        )
        .fold(0, (sum, e) => sum + e.cents);

    lines.add(
      CategoryLine(
        category: category,
        plannedCents: planAt(category.id, start),
        carriedCents: carried,
        spentCents: spent,
      ),
    );
  }

  return PeriodView(start: start, end: end, lines: lines);
}

/// How many periods of this payday cycle lie entirely before [start].
///
/// Counted from the earliest entry, so a new app with no history plans nothing
/// for periods that never happened. With no entries there are no earlier
/// periods and every category starts at zero.
List<DateTime> _earlierStarts(
  DateTime start,
  PeriodFrame frame,
  List<Entry> entries,
) {
  if (entries.isEmpty) return const [];
  var earliest = entries.first.date;
  for (final entry in entries) {
    if (entry.date.isBefore(earliest)) earliest = entry.date;
  }
  final starts = <DateTime>[];
  var cursor = frame.startOf(earliest);
  while (cursor.isBefore(start)) {
    starts.add(cursor);
    cursor = frame.next(cursor);
    if (starts.length > 600) break; // fifty years of periods is a corrupt date
  }
  return starts;
}

/// The plan a category carries when it has never been given one for a period:
/// the number on the category itself, which is what every period read before
/// plans belonged to periods.
int _fallback(List<Category> categories, String categoryId) {
  for (final c in categories) {
    if (c.id == categoryId) return c.plannedCents;
  }
  return 0;
}

/// A bill that comes back every month: rent, electricity, a phone plan.
///
/// A pay period does not line up with a calendar month, so a bill has to be
/// placed inside the period rather than assumed to belong to it. With a payday
/// of the 25th, the period runs 25 August to 25 September, and a bill due on
/// the 5th belongs to the September side of that period while a bill due on the
/// 26th belongs to the August side. Placing both in the first month would put
/// half of every household's bills in the wrong period.
class Bill {
  const Bill({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.categoryId,
    required this.cents,
    required this.dayOfMonth,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String categoryId;
  final int cents;

  /// The day the bill falls due, 1 to 31. A month too short for it uses that
  /// month's last day, which is how a bill on the 31st behaves in February.
  final int dayOfMonth;

  String name(String locale) => locale == 'ar' ? nameAr : nameEn;

  Map<String, Object?> toJson() => {
    'id': id,
    'en': nameEn,
    'ar': nameAr,
    'cat': categoryId,
    'cents': cents,
    'day': dayOfMonth,
  };

  static Bill fromJson(Map<String, Object?> json) => Bill(
    id: json['id'] as String,
    nameEn: json['en'] as String,
    nameAr: json['ar'] as String,
    categoryId: json['cat'] as String,
    cents: json['cents'] as int,
    dayOfMonth: (json['day'] as int).clamp(1, 31),
  );
}

/// The last day of the month that holds [date].
int _lastDayOfMonth(DateTime date) => DateTime(date.year, date.month + 1, 0).day;

/// The date [bill] falls due inside the period that starts at [start].
///
/// The day is clamped to the length of the month it lands in, so the answer is
/// always a real date and never rolls into the next month.
DateTime billDueIn(Bill bill, DateTime start) {
  final day = bill.dayOfMonth.clamp(1, 31);
  DateTime placeIn(DateTime month) {
    final last = _lastDayOfMonth(month);
    return DateTime(month.year, month.month, day.clamp(1, last));
  }

  final inStartMonth = placeIn(start);
  if (!inStartMonth.isBefore(start)) return inStartMonth;
  return placeIn(DateTime(start.year, start.month + 1, 1));
}

/// A bill and the date it falls due in one period.
class DueBill {
  const DueBill(this.bill, this.due);
  final Bill bill;
  final DateTime due;
}

/// Every bill of the period that starts at [start], earliest first.
///
/// A bill due on the payday itself belongs to the period that starts that day,
/// not to the one that just ended: the money that pays it arrived that morning.
List<DueBill> billsDueIn(
  DateTime start,
  int paydayDay,
  List<Bill> bills, {
  PeriodFrame? frame,
}) {
  final end = (frame ?? MonthlyFrame(paydayDay)).next(start);
  final due = <DueBill>[];
  for (final bill in bills) {
    final date = billDueIn(bill, start);
    if (!date.isBefore(end)) continue;
    due.add(DueBill(bill, date));
  }
  due.sort((a, b) => a.due.compareTo(b.due));
  return due;
}

/// The periods up to and including the one that holds [anyDay], oldest first.
///
/// This is what a person needs to see a habit rather than a month: three periods
/// where the plan was met and one where it was not says something a single
/// period cannot. Periods before the first recorded spending are left out, so a
/// new planner does not open onto a wall of empty months that never happened.
List<PeriodView> periodHistory({
  required List<Category> categories,
  required List<Entry> entries,
  required int paydayDay,
  required DateTime anyDay,
  int count = 6,
  PlanBook? plans,
  PeriodFrame? frame,
}) {
  if (count < 1) return const [];
  final f = frame ?? MonthlyFrame(paydayDay);
  final newest = f.startOf(anyDay);
  final starts = <DateTime>[newest];
  var cursor = newest;
  while (starts.length < count) {
    cursor = f.previous(cursor);
    starts.add(cursor);
  }
  final history = [
    for (final start in starts.reversed)
      buildPeriod(
        categories: categories,
        entries: entries,
        paydayDay: paydayDay,
        anyDay: start,
        plans: plans,
        frame: f,
      ),
  ];
  // Drop the periods that end before the first recorded spending. A plan with
  // no history behind it should not open onto months that never happened; the
  // test is the date, not a zero, because a period can hold a plan and no
  // spending and still be real.
  if (entries.isEmpty) return history;
  var earliest = entries.first.date;
  for (final entry in entries) {
    if (entry.date.isBefore(earliest)) earliest = entry.date;
  }
  final firstSpend = f.startOf(earliest);
  final first = history.indexWhere((p) => !p.start.isBefore(firstSpend));
  return first <= 0 ? history : history.sublist(first);
}
