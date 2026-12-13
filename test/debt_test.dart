import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/debt.dart';

/// The worked example the arithmetic is checked against, in whole numbers:
/// 1,200.00 owed at 12% a year, paying 110.00 a month, clears in 12 months and
/// costs 77.11 in interest. Every month of that sum is written out below, so
/// the total can be added by hand.
void main() {
  const example = Debt(
    id: 'd',
    name: 'Example',
    principalCents: 120000,
    annualBps: 1200,
    paymentCents: 11000,
  );

  test('the worked example clears in 12 months for 77.11 of interest', () {
    final plan = payoff(example);
    expect(plan.neverClears, isFalse);
    expect(plan.months, 12);
    expect(plan.interestCents, 7711);
    // Paid: eleven full payments and a last one of 67.11.
    expect(plan.paidCents, 120000 + 7711);
  });

  test('every month of the example is the number it should be', () {
    final rows = schedule(example);
    expect(rows.length, 12);
    const interestByMonth = [
      1200, 1102, 1003, 903, 802, 700, 597, 493, 388, 282, 175, 66,
    ];
    for (var i = 0; i < rows.length; i++) {
      expect(rows[i].interestCents, interestByMonth[i], reason: 'month ${i + 1}');
    }
    expect(rows.last.balanceCents, 0);
    expect(rows.last.paymentCents, 6711, reason: 'the last month pays what is left');
  });

  test('a payment that does not cover the interest never clears', () {
    const stuck = Debt(
      id: 's',
      name: 'Stuck',
      principalCents: 1000000,
      annualBps: 1200,
      paymentCents: 10000, // exactly one month of interest, nothing off
    );
    final plan = payoff(stuck);
    expect(plan.neverClears, isTrue);
    expect(plan.months, 0);
  });

  test('no interest is no interest', () {
    const free = Debt(
      id: 'f',
      name: 'Free',
      principalCents: 50000,
      annualBps: 0,
      paymentCents: 10000,
    );
    final plan = payoff(free);
    expect(plan.interestCents, 0);
    expect(plan.months, 5);
  });
}
