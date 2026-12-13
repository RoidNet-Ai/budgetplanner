/// A debt with interest, worked out month by month in integer hundredths.
///
/// The convention is stated on the screen, not hidden here: interest is charged
/// once a month on the balance at the start of that month, at one twelfth of
/// the annual rate, and the payment comes off after it. That is the usual way a
/// consumer instalment is quoted, and it is the assumption a person can check
/// against their own statement. A flat rate quoted on the original principal
/// gives a much smaller number, so the screen says which one this is.
library;

/// A debt the person is paying off.
class Debt {
  const Debt({
    required this.id,
    required this.name,
    required this.principalCents,
    required this.annualBps,
    required this.paymentCents,
  });

  final String id;
  final String name;

  /// What is owed now, in hundredths.
  final int principalCents;

  /// The annual rate in basis points: 1200 is 12.00% a year.
  final int annualBps;

  /// What is paid each month, in hundredths.
  final int paymentCents;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'principal': principalCents,
    'bps': annualBps,
    'payment': paymentCents,
  };

  static Debt fromJson(Map<String, Object?> json) => Debt(
    id: json['id'] as String,
    name: json['name'] as String,
    principalCents: (json['principal'] as num).toInt(),
    annualBps: (json['bps'] as num).toInt(),
    paymentCents: (json['payment'] as num).toInt(),
  );
}

/// One month of the payoff.
class DebtMonth {
  const DebtMonth({
    required this.interestCents,
    required this.paymentCents,
    required this.balanceCents,
  });

  final int interestCents;
  final int paymentCents;
  final int balanceCents;
}

/// What the person asked for: how long, and what it costs.
class Payoff {
  const Payoff({
    required this.months,
    required this.interestCents,
    required this.paidCents,
    required this.neverClears,
  });

  /// Months until the balance is zero. When [neverClears] this is the number of
  /// months that were simulated before the arithmetic gave up.
  final int months;
  final int interestCents;
  final int paidCents;

  /// True when the payment does not cover the interest, so the balance never
  /// falls. Saying so is the only honest answer: a schedule that runs forever
  /// is not a payoff plan.
  final bool neverClears;
}

/// One month's interest on [balanceCents] at [annualBps], rounded to the
/// hundredth, halves up. One twelfth of the annual rate, in whole hundredths.
int monthlyInterest(int balanceCents, int annualBps) =>
    (balanceCents * annualBps + 60000) ~/ 120000;

/// The payoff for [debt], month by month.
///
/// The last month pays only what is left, so the total paid is the sum of the
/// payments actually made rather than a multiple of the standing payment.
Payoff payoff(Debt debt, {int maxMonths = 600}) {
  var balance = debt.principalCents;
  var interest = 0;
  var paid = 0;
  var months = 0;
  if (balance <= 0 || debt.paymentCents <= 0) {
    return Payoff(
      months: 0,
      interestCents: 0,
      paidCents: 0,
      neverClears: balance > 0,
    );
  }
  while (balance > 0 && months < maxMonths) {
    final charge = monthlyInterest(balance, debt.annualBps);
    // A payment that does not cover the month's interest leaves the balance
    // where it is or growing, so the debt never clears.
    if (debt.paymentCents <= charge) {
      return Payoff(
        months: months,
        interestCents: interest,
        paidCents: paid,
        neverClears: true,
      );
    }
    final payment = debt.paymentCents < balance + charge
        ? debt.paymentCents
        : balance + charge;
    balance = balance + charge - payment;
    interest += charge;
    paid += payment;
    months++;
  }
  return Payoff(
    months: months,
    interestCents: interest,
    paidCents: paid,
    neverClears: balance > 0,
  );
}

/// The whole schedule, for a screen that wants to show it.
List<DebtMonth> schedule(Debt debt, {int maxMonths = 600}) {
  final out = <DebtMonth>[];
  var balance = debt.principalCents;
  while (balance > 0 && out.length < maxMonths) {
    final charge = monthlyInterest(balance, debt.annualBps);
    if (debt.paymentCents <= charge) break;
    final payment = debt.paymentCents < balance + charge
        ? debt.paymentCents
        : balance + charge;
    balance = balance + charge - payment;
    out.add(
      DebtMonth(
        interestCents: charge,
        paymentCents: payment,
        balanceCents: balance,
      ),
    );
  }
  return out;
}
