import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/period.dart';

/// The cross-period view: several pay periods side by side.
///
/// The failure that matters is an off-by-one period: a history that starts one
/// month late, or repeats a month, makes a habit look better or worse than it
/// is. These cases pin the month boundaries with a payday that is not the first.
void main() {
  const categories = [
    Category(id: 'home', nameEn: 'Home', nameAr: 'البيت', plannedCents: 100000),
    Category(id: 'food', nameEn: 'Food', nameAr: 'الطعام', plannedCents: 50000),
  ];

  Entry spend(int cents, DateTime when) =>
      Entry(id: 'e${when.microsecondsSinceEpoch}', categoryId: 'home', cents: cents, date: when);

  test('the newest period is the one that holds the day given', () {
    final history = periodHistory(
      categories: categories,
      entries: [spend(1000, DateTime(2027, 3, 26))],
      paydayDay: 25,
      anyDay: DateTime(2027, 4, 10),
      count: 3,
    );
    expect(history.last.start, DateTime(2027, 3, 25));
    expect(history.last.end, DateTime(2027, 4, 25));
  });

  test('periods step back one month at a time, in order', () {
    final history = periodHistory(
      categories: categories,
      entries: [
        spend(1000, DateTime(2027, 1, 26)),
        spend(2000, DateTime(2027, 2, 26)),
        spend(3000, DateTime(2027, 3, 26)),
      ],
      paydayDay: 25,
      anyDay: DateTime(2027, 3, 26),
      count: 3,
    );
    expect(history.map((p) => p.start).toList(), [
      DateTime(2027, 1, 25),
      DateTime(2027, 2, 25),
      DateTime(2027, 3, 25),
    ]);
    expect(history.map((p) => p.spentCents).toList(), [1000, 2000, 3000]);
  });

  test('a spending date lands in the period that contains it', () {
    final history = periodHistory(
      categories: categories,
      entries: [
        // 5 April falls in the period that started 25 March.
        spend(4200, DateTime(2027, 4, 5)),
      ],
      paydayDay: 25,
      anyDay: DateTime(2027, 4, 6),
      count: 2,
    );
    expect(history.single.start, DateTime(2027, 3, 25));
    expect(history.single.spentCents, 4200);
  });

  test('periods before the first recorded spending are left out', () {
    final history = periodHistory(
      categories: categories,
      entries: [spend(500, DateTime(2027, 3, 26))],
      paydayDay: 25,
      anyDay: DateTime(2027, 3, 27),
      count: 6,
    );
    expect(history.length, 1);
    expect(history.single.start, DateTime(2027, 3, 25));
  });

  test('a payday of the first still gives calendar months', () {
    final history = periodHistory(
      categories: categories,
      entries: [
        spend(100, DateTime(2027, 2, 2)),
        spend(200, DateTime(2027, 3, 2)),
      ],
      paydayDay: 1,
      anyDay: DateTime(2027, 3, 15),
      count: 2,
    );
    expect(history.map((p) => p.start).toList(), [
      DateTime(2027, 2, 1),
      DateTime(2027, 3, 1),
    ]);
  });

  test('carry runs forward across the history, not period by period', () {
    // Nothing spent in February leaves the whole plan carried into March.
    final history = periodHistory(
      categories: categories,
      entries: [spend(1000, DateTime(2027, 1, 26))],
      paydayDay: 25,
      anyDay: DateTime(2027, 3, 27),
      count: 3,
    );
    final home = history.map(
      (p) => p.lines.firstWhere((l) => l.category.id == 'home'),
    );
    expect(home.map((l) => l.availableCents).toList(), [99000, 199000, 299000]);
  });
}
