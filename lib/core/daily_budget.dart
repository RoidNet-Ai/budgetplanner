/// The daily money questions, as pure arithmetic over integer hundredths.
///
/// "Safe to spend today" is the one number the home screen leads with: what
/// is left in the period, minus the unpaid bills still due before the period
/// ends, spread over the days that remain (today included). Reserving the
/// bills is the honest part: money already promised to rent is not safe to
/// spend on lunch, however large the period balance looks.
library;

import 'period.dart';

/// One unpaid bill still due inside the period.
class UpcomingBill {
  const UpcomingBill({required this.bill, required this.due});
  final Bill bill;
  final DateTime due;
}

/// The daily picture for one period on one day.
class DailyBudget {
  const DailyBudget({
    required this.availableCents,
    required this.reservedBillsCents,
    required this.spendableCents,
    required this.daysRemaining,
    required this.safeTodayCents,
    required this.spentTodayCents,
    required this.nextBill,
  });

  /// Left in the whole period (planned + carried - spent).
  final int availableCents;

  /// Unpaid bills due from today until the period ends.
  final int reservedBillsCents;

  /// Available minus the reserved bills: money with no job yet.
  final int spendableCents;

  /// Days from today to the period end, today included, at least 1.
  final int daysRemaining;

  /// Spendable spread over the remaining days. Negative when the period is
  /// already over-committed; shown as it is, never clamped to a comforting
  /// zero.
  final int safeTodayCents;

  final int spentTodayCents;

  /// The next unpaid bill due, or null when none is coming this period.
  final UpcomingBill? nextBill;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Floor division: -7 over 2 days is -4 a day, not -3, because rounding a
/// shortfall toward zero would promise money that is not there.
int _floorDiv(int a, int b) {
  final q = a ~/ b;
  return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
}

/// Build the daily picture. [period] is the period containing [today];
/// [upcoming] is every unpaid bill due in that period (paid ones are the
/// caller's to filter out, because only the store knows the paid marks).
DailyBudget dailyBudget({
  required PeriodView period,
  required List<Entry> entries,
  required List<UpcomingBill> upcoming,
  required DateTime today,
}) {
  final day = _day(today);
  final remaining = period.end.difference(day).inDays;
  final daysRemaining = remaining < 1 ? 1 : remaining;
  final coming = upcoming.where((u) => !_day(u.due).isBefore(day)).toList()
    ..sort((a, b) => a.due.compareTo(b.due));
  final reserved = coming.fold(0, (sum, u) => sum + u.bill.cents);
  final spendable = period.availableCents - reserved;
  final spentToday = entries
      .where((e) => _day(e.date) == day)
      .fold(0, (sum, e) => sum + e.cents);
  return DailyBudget(
    availableCents: period.availableCents,
    reservedBillsCents: reserved,
    spendableCents: spendable,
    daysRemaining: daysRemaining,
    safeTodayCents: _floorDiv(spendable, daysRemaining),
    spentTodayCents: spentToday,
    nextBill: coming.isEmpty ? null : coming.first,
  );
}

/// A savings goal: a name, a target, and what is saved so far.
///
/// One goal is free, more are Pro. Goals already created are never locked
/// when Pro ends: the gate is only on creating a new one past the free
/// count, because a person's own data is not a hostage.
class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetCents,
    required this.savedCents,
  });

  final String id;
  final String name;
  final int targetCents;
  final int savedCents;

  int get remainingCents =>
      targetCents > savedCents ? targetCents - savedCents : 0;

  bool get reached => targetCents > 0 && savedCents >= targetCents;

  /// 0..1 for the progress bar; 0 when there is no target to measure.
  double get progress {
    if (targetCents <= 0) return 0;
    return (savedCents / targetCents).clamp(0.0, 1.0);
  }

  int get percent => (progress * 100).round();

  SavingsGoal copyWith({String? name, int? targetCents, int? savedCents}) =>
      SavingsGoal(
        id: id,
        name: name ?? this.name,
        targetCents: targetCents ?? this.targetCents,
        savedCents: savedCents ?? this.savedCents,
      );

  /// Add (or, with a negative amount, take back) saved money. Never below
  /// zero: a goal cannot hold less than nothing.
  SavingsGoal addSaved(int cents) {
    final next = savedCents + cents;
    return copyWith(savedCents: next < 0 ? 0 : next);
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'target': targetCents,
    'saved': savedCents,
  };

  static SavingsGoal fromJson(Map<String, Object?> json) => SavingsGoal(
    id: json['id'] as String,
    name: json['name'] as String,
    targetCents: (json['target'] as num).toInt(),
    savedCents: (json['saved'] as num).toInt(),
  );
}

/// Goals included without Pro.
const int freeGoalCount = 1;

/// Whether a new goal may be created. Existing goals stay fully usable
/// either way; this only gates creation past the free count.
bool canAddGoal({required bool isPro, required int existingCount}) =>
    isPro || existingCount < freeGoalCount;
