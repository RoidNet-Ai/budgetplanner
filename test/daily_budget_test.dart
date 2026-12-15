import 'package:budgetplanner/core/daily_budget.dart';
import 'package:budgetplanner/core/insights.dart';
import 'package:budgetplanner/core/debt.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:flutter_test/flutter_test.dart';

PeriodView period({
  int planned = 300000,
  int spent = 100000,
  DateTime? start,
  DateTime? end,
}) {
  final s = start ?? DateTime(2026, 12, 1);
  return PeriodView(
    start: s,
    end: end ?? DateTime(2027, 1, 1),
    lines: [
      CategoryLine(
        category: const Category(
          id: 'food',
          nameEn: 'Food',
          nameAr: 'الطعام',
          plannedCents: 0,
        ),
        plannedCents: planned,
        carriedCents: 0,
        spentCents: spent,
      ),
    ],
  );
}

Bill bill(String id, int cents, int day) => Bill(
  id: id,
  nameEn: id,
  nameAr: id,
  categoryId: 'home',
  cents: cents,
  dayOfMonth: day,
);

void main() {
  group('safe to spend today', () {
    test('available minus upcoming bills over remaining days', () {
      // Available 2000.00, rent 950.00 due in 6 days, 17 days left
      // (15 Dec to 1 Jan): spendable 1050.00, safe 61.76 a day.
      final d = dailyBudget(
        period: period(),
        entries: [
          Entry(
            id: 'e1',
            categoryId: 'food',
            cents: 3250,
            date: DateTime(2026, 12, 15),
          ),
          Entry(
            id: 'e2',
            categoryId: 'food',
            cents: 1000,
            date: DateTime(2026, 12, 14),
          ),
        ],
        upcoming: [
          UpcomingBill(bill: bill('rent', 95000, 21), due: DateTime(2026, 12, 21)),
        ],
        today: DateTime(2026, 12, 15),
      );
      expect(d.availableCents, 200000);
      expect(d.reservedBillsCents, 95000);
      expect(d.spendableCents, 105000);
      expect(d.daysRemaining, 17);
      expect(d.safeTodayCents, 6176);
      expect(d.spentTodayCents, 3250);
      expect(d.nextBill?.bill.id, 'rent');
    });

    test('past bills are not reserved and next bill is the earliest', () {
      final d = dailyBudget(
        period: period(),
        entries: const [],
        upcoming: [
          UpcomingBill(bill: bill('phone', 21500, 26), due: DateTime(2026, 12, 26)),
          UpcomingBill(bill: bill('old', 5000, 5), due: DateTime(2026, 12, 5)),
          UpcomingBill(bill: bill('net', 10000, 20), due: DateTime(2026, 12, 20)),
        ],
        today: DateTime(2026, 12, 15),
      );
      expect(d.reservedBillsCents, 31500);
      expect(d.nextBill?.bill.id, 'net');
    });

    test('over-committed period shows a negative safe amount, floored', () {
      final d = dailyBudget(
        period: period(planned: 10000, spent: 0),
        entries: const [],
        upcoming: [
          UpcomingBill(bill: bill('rent', 10007, 16), due: DateTime(2026, 12, 16)),
        ],
        today: DateTime(2026, 12, 30),
      );
      // Spendable -0.07 over 2 days floors to -0.04, never rounded up.
      expect(d.daysRemaining, 2);
      expect(d.safeTodayCents, -4);
    });

    test('last day of the period divides by one', () {
      final d = dailyBudget(
        period: period(),
        entries: const [],
        upcoming: const [],
        today: DateTime(2026, 12, 31),
      );
      expect(d.daysRemaining, 1);
      expect(d.safeTodayCents, 200000);
      expect(d.nextBill, isNull);
    });
  });

  group('savings goals', () {
    test('progress, remaining, reached', () {
      const g = SavingsGoal(
        id: 'g1',
        name: 'Trip',
        targetCents: 300000,
        savedCents: 185000,
      );
      expect(g.percent, 62);
      expect(g.remainingCents, 115000);
      expect(g.reached, isFalse);
      expect(g.addSaved(115000).reached, isTrue);
      expect(g.addSaved(-999999).savedCents, 0);
    });

    test('one goal free, more are Pro, existing never gated', () {
      expect(canAddGoal(isPro: false, existingCount: 0), isTrue);
      expect(canAddGoal(isPro: false, existingCount: 1), isFalse);
      expect(canAddGoal(isPro: false, existingCount: 5), isFalse);
      expect(canAddGoal(isPro: true, existingCount: 5), isTrue);
    });

    test('json round trip', () {
      const g = SavingsGoal(
        id: 'g1',
        name: 'رحلة',
        targetCents: 100,
        savedCents: 40,
      );
      final back = SavingsGoal.fromJson(g.toJson());
      expect(back.name, 'رحلة');
      expect(back.savedCents, 40);
    });
  });

  group('report and CSV', () {
    test('lines sorted by spent, top category, totals', () {
      final view = PeriodView(
        start: DateTime(2026, 12, 1),
        end: DateTime(2027, 1, 1),
        lines: const [
          CategoryLine(
            category: Category(id: 'food', nameEn: 'Food', nameAr: 'طعام', plannedCents: 0),
            plannedCents: 90000,
            carriedCents: 0,
            spentCents: 45000,
          ),
          CategoryLine(
            category: Category(id: 'home', nameEn: 'Home', nameAr: 'بيت', plannedCents: 0),
            plannedCents: 120000,
            carriedCents: 0,
            spentCents: 95000,
          ),
        ],
      );
      final r = periodReport(view);
      expect(r.top?.category.id, 'home');
      expect(r.plannedCents, 210000);
      expect(r.spentCents, 140000);
      expect(r.shareOf(r.lines.first), closeTo(95000 / 140000, 0.001));
    });

    test('csv is oldest first, escaped, plain decimals', () {
      final csv = entriesCsv(
        entries: [
          Entry(id: 'e2', categoryId: 'food', cents: 1250, date: DateTime(2026, 12, 3)),
          Entry(id: 'e1', categoryId: 'odd', cents: 100000, date: DateTime(2026, 12, 1)),
        ],
        categories: const [
          Category(id: 'food', nameEn: 'Food', nameAr: 'طعام', plannedCents: 0),
          Category(id: 'odd', nameEn: 'A, "B"', nameAr: 'غريب', plannedCents: 0),
        ],
        locale: 'en',
      );
      expect(
        csv,
        'date,category,amount\n'
        '2026-12-01,"A, ""B""",1000.00\n'
        '2026-12-03,Food,12.50\n',
      );
    });
  });

  group('cash-flow forecast', () {
    test('enough until payday', () {
      final f = forecastCashflow(
        availableCents: 200000,
        bills: [
          ForecastBill(name: 'Rent', cents: 95000, due: DateTime(2026, 12, 21)),
          ForecastBill(name: 'Phone', cents: 21500, due: DateTime(2026, 12, 26)),
        ],
        today: DateTime(2026, 12, 15),
        nextPayday: DateTime(2027, 1, 1),
        expectedIncomeCents: 420000,
      );
      expect(f.enoughUntilPayday, isTrue);
      expect(f.dueBeforePaydayCents, 116500);
      expect(f.shortfallCents, 0);
      expect(f.afterPaydayCents, 200000 - 116500 + 420000);
    });

    test('shortfall amount and the date it first bites', () {
      final f = forecastCashflow(
        availableCents: 100000,
        bills: [
          ForecastBill(name: 'Rent', cents: 95000, due: DateTime(2026, 12, 21)),
          ForecastBill(name: 'Phone', cents: 21500, due: DateTime(2026, 12, 26)),
          // Due on payday itself: the new money pays it, not counted.
          ForecastBill(name: 'Gym', cents: 5000, due: DateTime(2027, 1, 1)),
        ],
        today: DateTime(2026, 12, 15),
        nextPayday: DateTime(2027, 1, 1),
      );
      expect(f.enoughUntilPayday, isFalse);
      expect(f.shortfallCents, 16500);
      expect(f.shortfallDate, DateTime(2026, 12, 26));
    });
  });

  group('debt payoff plans', () {
    final debts = [
      const Debt(
        id: 'small',
        name: 'Phone',
        principalCents: 60000,
        annualBps: 0,
        paymentCents: 10000,
      ),
      const Debt(
        id: 'card',
        name: 'Card',
        principalCents: 120000,
        annualBps: 2400,
        paymentCents: 11000,
      ),
    ];

    test('snowball clears the smallest first', () {
      final plan = debtPlan(debts, strategy: DebtStrategy.snowball);
      expect(plan.neverClears, isFalse);
      expect(plan.clearOrder.first, 'small');
      expect(plan.months, greaterThan(0));
    });

    test('avalanche costs no more interest than snowball here', () {
      final snow = debtPlan(debts, strategy: DebtStrategy.snowball);
      final aval = debtPlan(debts, strategy: DebtStrategy.avalanche);
      expect(aval.neverClears, isFalse);
      expect(aval.interestCents, lessThanOrEqualTo(snow.interestCents));
      expect(aval.clearOrder.toSet(), {'small', 'card'});
    });

    test('extra money shortens the plan', () {
      final base = debtPlan(debts, strategy: DebtStrategy.avalanche);
      final extra = debtPlan(
        debts,
        strategy: DebtStrategy.avalanche,
        extraCents: 20000,
      );
      expect(extra.months, lessThan(base.months));
      expect(extra.interestCents, lessThan(base.interestCents));
    });

    test('no debts is a zero plan; unpayable never clears', () {
      expect(
        debtPlan(const [], strategy: DebtStrategy.snowball).months,
        0,
      );
      final stuck = debtPlan(
        const [
          Debt(
            id: 'x',
            name: 'X',
            principalCents: 100000,
            annualBps: 2400,
            paymentCents: 1000,
          ),
        ],
        strategy: DebtStrategy.snowball,
        maxMonths: 24,
      );
      expect(stuck.neverClears, isTrue);
    });
  });
}
