/// Reports, cash-flow forecast and debt payoff plans: pure arithmetic over
/// the data the person already entered. Nothing here invents income or
/// promises accuracy; the forecast is labelled an estimate on screen.
library;

import 'debt.dart';
import 'period.dart';

/// One category's spending in a report, biggest first.
class ReportLine {
  const ReportLine({
    required this.category,
    required this.plannedCents,
    required this.spentCents,
  });
  final Category category;
  final int plannedCents;
  final int spentCents;

  /// Spent minus planned: positive is over plan.
  int get overCents => spentCents - plannedCents;
}

/// A period report: where the money went, and plan against actual.
class PeriodReport {
  const PeriodReport({required this.lines});
  final List<ReportLine> lines;

  int get plannedCents => lines.fold(0, (s, l) => s + l.plannedCents);
  int get spentCents => lines.fold(0, (s, l) => s + l.spentCents);
  int get maxSpentCents =>
      lines.fold(0, (m, l) => l.spentCents > m ? l.spentCents : m);

  /// The category that took the most, or null when nothing was spent.
  ReportLine? get top =>
      lines.isEmpty || lines.first.spentCents <= 0 ? null : lines.first;

  /// Share of total spending for one line, 0..1.
  double shareOf(ReportLine line) =>
      spentCents <= 0 ? 0 : line.spentCents / spentCents;
}

PeriodReport periodReport(PeriodView period) {
  final lines = [
    for (final l in period.lines)
      ReportLine(
        category: l.category,
        plannedCents: l.plannedCents,
        spentCents: l.spentCents,
      ),
  ]..sort((a, b) => b.spentCents.compareTo(a.spentCents));
  return PeriodReport(lines: lines);
}

String _csvCell(String value) {
  if (value.contains(',') || value.contains('"') || value.contains('\n')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _amount(int cents) {
  final sign = cents < 0 ? '-' : '';
  final abs = cents.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// Every entry as CSV, oldest first. Export is free forever: the data is
/// the person's, and locking it behind Pro would break that promise.
/// Amounts are plain decimals with a dot, whatever the screen locale, so a
/// spreadsheet reads them as numbers.
String entriesCsv({
  required List<Entry> entries,
  required List<Category> categories,
  required String locale,
}) {
  final names = {for (final c in categories) c.id: c.name(locale)};
  final sorted = [...entries]..sort((a, b) => a.date.compareTo(b.date));
  final out = StringBuffer('date,category,amount\n');
  for (final e in sorted) {
    final d = e.date;
    final date =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    out.writeln(
      '$date,${_csvCell(names[e.categoryId] ?? e.categoryId)},'
      '${_amount(e.cents)}',
    );
  }
  return out.toString();
}

/// A bill the forecast knows is coming, with its real due date.
class ForecastBill {
  const ForecastBill({required this.name, required this.cents, required this.due});
  final String name;
  final int cents;
  final DateTime due;
}

/// Will the money last until the next payday?
class CashflowForecast {
  const CashflowForecast({
    required this.availableCents,
    required this.dueBeforePaydayCents,
    required this.nextPayday,
    required this.shortfallCents,
    required this.shortfallDate,
    required this.afterPaydayCents,
  });

  final int availableCents;

  /// Unpaid bills due from today up to (not including) the next payday.
  final int dueBeforePaydayCents;
  final DateTime nextPayday;

  /// How much is missing before payday; 0 when the money covers the bills.
  final int shortfallCents;

  /// The due date on which the running total first passes what is
  /// available, or null when it never does.
  final DateTime? shortfallDate;

  /// Available - bills + expected pay: where the person lands on payday,
  /// before any new spending. An estimate, labelled as one.
  final int afterPaydayCents;

  bool get enoughUntilPayday => shortfallCents <= 0;
}

CashflowForecast forecastCashflow({
  required int availableCents,
  required List<ForecastBill> bills,
  required DateTime today,
  required DateTime nextPayday,
  int expectedIncomeCents = 0,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final payday = DateTime(nextPayday.year, nextPayday.month, nextPayday.day);
  final coming =
      bills
          .where((b) {
            final due = DateTime(b.due.year, b.due.month, b.due.day);
            return !due.isBefore(day) && due.isBefore(payday);
          })
          .toList()
        ..sort((a, b) => a.due.compareTo(b.due));
  var running = 0;
  DateTime? shortfallDate;
  for (final b in coming) {
    running += b.cents;
    if (shortfallDate == null && running > availableCents) {
      shortfallDate = DateTime(b.due.year, b.due.month, b.due.day);
    }
  }
  final shortfall = running > availableCents ? running - availableCents : 0;
  return CashflowForecast(
    availableCents: availableCents,
    dueBeforePaydayCents: running,
    nextPayday: payday,
    shortfallCents: shortfall,
    shortfallDate: shortfallDate,
    afterPaydayCents: availableCents - running + expectedIncomeCents,
  );
}

/// How extra money is aimed at several debts.
enum DebtStrategy { snowball, avalanche }

/// The result of aiming one fixed monthly total at every debt.
class DebtPlan {
  const DebtPlan({
    required this.strategy,
    required this.months,
    required this.interestCents,
    required this.neverClears,
    required this.clearOrder,
  });
  final DebtStrategy strategy;

  /// Months until every debt is zero (or the cap when [neverClears]).
  final int months;
  final int interestCents;
  final bool neverClears;

  /// Debt ids in the order they clear.
  final List<String> clearOrder;
}

/// Simulate paying every debt's own monthly payment, plus [extraCents],
/// as one fixed total: minimums first, the rest aimed at the target debt
/// (smallest balance for snowball, highest rate for avalanche). When a
/// debt clears, its payment rolls into the aim, which is the whole point
/// of both methods. Interest follows core/debt.dart's convention.
DebtPlan debtPlan(
  List<Debt> debts, {
  required DebtStrategy strategy,
  int extraCents = 0,
  int maxMonths = 600,
}) {
  final alive = [
    for (final d in debts)
      if (d.principalCents > 0)
        _DebtState(d.id, d.principalCents, d.annualBps, d.paymentCents),
  ];
  if (alive.isEmpty) {
    return DebtPlan(
      strategy: strategy,
      months: 0,
      interestCents: 0,
      neverClears: false,
      clearOrder: const [],
    );
  }
  final budget =
      alive.fold(0, (s, d) => s + d.paymentCents) +
      (extraCents > 0 ? extraCents : 0);
  var interest = 0;
  var months = 0;
  final order = <String>[];

  int targetIndex() {
    var best = -1;
    for (var i = 0; i < alive.length; i++) {
      if (alive[i].balance <= 0) continue;
      if (best < 0) {
        best = i;
        continue;
      }
      final a = alive[i];
      final b = alive[best];
      final better = strategy == DebtStrategy.snowball
          ? a.balance < b.balance
          : a.annualBps > b.annualBps ||
                (a.annualBps == b.annualBps && a.balance < b.balance);
      if (better) best = i;
    }
    return best;
  }

  while (alive.any((d) => d.balance > 0) && months < maxMonths) {
    months++;
    var money = budget;
    // Interest first, on the balance at the start of the month.
    for (final d in alive) {
      if (d.balance <= 0) continue;
      final charge = monthlyInterest(d.balance, d.annualBps);
      d.balance += charge;
      interest += charge;
    }
    // Minimums: each debt's own payment, capped at what it owes.
    for (final d in alive) {
      if (d.balance <= 0 || money <= 0) continue;
      final pay = d.paymentCents < d.balance ? d.paymentCents : d.balance;
      final actual = pay < money ? pay : money;
      d.balance -= actual;
      money -= actual;
    }
    // The rest is aimed, and re-aimed within the month when a debt clears.
    while (money > 0) {
      final t = targetIndex();
      if (t < 0) break;
      final d = alive[t];
      final pay = money < d.balance ? money : d.balance;
      d.balance -= pay;
      money -= pay;
    }
    for (final d in alive) {
      if (d.balance <= 0 && !order.contains(d.id)) order.add(d.id);
    }
  }
  final never = alive.any((d) => d.balance > 0);
  return DebtPlan(
    strategy: strategy,
    months: months,
    interestCents: interest,
    neverClears: never,
    clearOrder: order,
  );
}

class _DebtState {
  _DebtState(this.id, this.balance, this.annualBps, this.paymentCents);
  final String id;
  int balance;
  final int annualBps;
  final int paymentCents;
}
