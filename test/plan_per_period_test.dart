import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';

/// A plan belongs to a period. The single number per category it replaced is
/// migrated, and the migration has one rule: no number a person has already
/// seen may move.
void main() {
  const payday = 25;

  List<Category> categories() => const [
    Category(
      id: 'home',
      nameEn: 'Home',
      nameAr: 'البيت',
      plannedCents: 180000,
    ),
    Category(
      id: 'food',
      nameEn: 'Food',
      nameAr: 'الطعام',
      plannedCents: 90000,
    ),
  ];

  /// Three periods of spending, ending in the period that holds today.
  List<Entry> entries(DateTime currentStart) => [
    Entry(
      id: 'a',
      categoryId: 'home',
      cents: 50000,
      date: DateTime(currentStart.year, currentStart.month - 2, 26),
    ),
    Entry(
      id: 'b',
      categoryId: 'food',
      cents: 30000,
      date: DateTime(currentStart.year, currentStart.month - 1, 5),
    ),
    Entry(
      id: 'c',
      categoryId: 'home',
      cents: 20000,
      date: DateTime(currentStart.year, currentStart.month, 3),
    ),
  ];

  Future<Store> legacyStore(DateTime currentStart) async {
    SharedPreferences.setMockInitialValues({
      'locale': 'en',
      'payday': payday,
      'categories': jsonEncode([
        for (final c in categories()) c.toJson(),
      ]),
      'entries': jsonEncode([
        for (final e in entries(currentStart)) e.toJson(),
      ]),
    });
    return Store.open();
  }

  test('the migration moves no number a person has already seen', () async {
    final now = DateTime.now();
    final currentStart = periodStart(now, payday);
    final store = await legacyStore(currentStart);
    final cats = store.categories;
    final rows = store.entries;

    // What every period reads with the old single number per category.
    final before = [
      for (var back = 5; back >= 0; back--)
        buildPeriod(
          categories: cats,
          entries: rows,
          paydayDay: payday,
          anyDay: DateTime(
            currentStart.year,
            currentStart.month - back,
            currentStart.day,
          ),
        ),
    ];

    // Reading the plans migrates them. Then the same periods again.
    final book = store.plans;
    final after = [
      for (var back = 5; back >= 0; back--)
        buildPeriod(
          categories: cats,
          entries: rows,
          paydayDay: payday,
          anyDay: DateTime(
            currentStart.year,
            currentStart.month - back,
            currentStart.day,
          ),
          plans: book,
        ),
    ];

    for (var i = 0; i < before.length; i++) {
      expect(after[i].start, before[i].start);
      expect(after[i].plannedCents, before[i].plannedCents, reason: 'planned');
      expect(after[i].spentCents, before[i].spentCents, reason: 'spent');
      expect(after[i].carriedCents, before[i].carriedCents, reason: 'carried');
      expect(after[i].availableCents, before[i].availableCents,
          reason: 'available in period ${before[i].start}');
      for (var j = 0; j < before[i].lines.length; j++) {
        expect(after[i].lines[j].plannedCents, before[i].lines[j].plannedCents);
        expect(after[i].lines[j].carriedCents, before[i].lines[j].carriedCents);
      }
    }
  });

  test('the migration records a plan for every period that has spending', () async {
    // The fallback to the category's own number is what guarantees no history
    // moves, so the entries the migration writes cannot be proved load-bearing
    // by the invisibility test: a refactor that stopped writing them would
    // still compute the same numbers and nothing would notice. This is the test
    // that notices. Stored state that says what the arithmetic assumes is worth
    // having, and only this test keeps it there.
    final now = DateTime.now();
    final currentStart = periodStart(now, payday);
    SharedPreferences.setMockInitialValues({
      'locale': 'en',
      'payday': payday,
      'categories': jsonEncode([
        for (final c in categories()) c.toJson(),
      ]),
      'entries': jsonEncode([
        // One entry in each of the six periods ending with this one.
        for (var back = 5; back >= 0; back--)
          Entry(
            id: 'e$back',
            categoryId: 'home',
            cents: 1000,
            date: DateTime(currentStart.year, currentStart.month - back, 2),
          ).toJson(),
      ]),
    });
    final store = await Store.open();
    final book = store.plans;

    // Every period from the one holding the earliest spending up to this one.
    // The entries sit on the 2nd, and a period starts on the 25th, so the
    // earliest entry belongs to the period that starts a month earlier still.
    final expectedStarts = <DateTime>[];
    var cursor = periodStart(
      DateTime(currentStart.year, currentStart.month - 5, 2),
      payday,
    );
    while (!cursor.isAfter(currentStart)) {
      expectedStarts.add(cursor);
      cursor = periodEnd(cursor, payday);
    }
    expect(expectedStarts.length, greaterThanOrEqualTo(6));
    for (final c in categories()) {
      for (final start in expectedStarts) {
        expect(
          book.byPeriod[PlanBook.keyFor(c.id, start)],
          c.plannedCents,
          reason: '${c.id} has no migrated plan for the period of $start',
        );
      }
    }
    // And nothing outside that range was invented.
    expect(book.byPeriod.length, expectedStarts.length * categories().length);
  });

  test('a plan set in a past period applies from there on, not before', () async {
    final now = DateTime.now();
    final currentStart = periodStart(now, payday);
    final store = await legacyStore(currentStart);
    final cats = store.categories;
    final rows = store.entries;
    final middle = DateTime(currentStart.year, currentStart.month - 1, 25);
    final earliest = DateTime(currentStart.year, currentStart.month - 2, 25);

    await store.setPlan('food', middle, cents: 40000);
    final book = store.plans;

    PeriodView at(DateTime start) => buildPeriod(
      categories: cats,
      entries: rows,
      paydayDay: payday,
      anyDay: start,
      plans: book,
    );

    int food(PeriodView p) =>
        p.lines.firstWhere((l) => l.category.id == 'food').plannedCents;

    // The rule, spelled out: a period reads its own plan when it has one and
    // the most recent earlier plan when it does not.
    expect(food(at(middle)), 40000, reason: 'the period it was set in');
    // The migration gave the current period its own number, so a plan changed
    // behind it does not reach it: that is what keeps a migration invisible.
    expect(food(at(currentStart)), 90000, reason: 'a period with its own plan');
    // A period after every recorded plan has none, so it inherits the most
    // recent one, which is the current period's.
    expect(
      food(at(DateTime(currentStart.year, currentStart.month + 1, 25))),
      90000,
      reason: 'a period with no plan of its own inherits the latest before it',
    );
    expect(food(at(earliest)), 90000, reason: 'the period before it');
  });

  test('a category with no plan for a period carries only its own spending', () async {
    final now = DateTime.now();
    final currentStart = periodStart(now, payday);
    final store = await legacyStore(currentStart);
    final rows = store.entries;
    // A category added after the migration has no plan anywhere in the book.
    const added = Category(
      id: 'later',
      nameEn: 'Later',
      nameAr: 'لاحق',
      plannedCents: 0,
    );
    final cats = [...store.categories, added];
    final withSpend = [
      ...rows,
      Entry(
        id: 'd',
        categoryId: 'later',
        cents: 12000,
        date: DateTime(currentStart.year, currentStart.month - 1, 10),
      ),
    ];
    final view = buildPeriod(
      categories: cats,
      entries: withSpend,
      paydayDay: payday,
      anyDay: currentStart,
      plans: store.plans,
    );
    final line = view.lines.firstWhere((l) => l.category.id == 'later');
    expect(line.plannedCents, 0);
    expect(line.carriedCents, -12000);
    expect(line.availableCents, -12000);
    expect(line.overspent, isTrue);
  });

  test('a four-weekly store migrates one plan per 28-day period', () async {
    final now = DateTime.now();
    final frame = FourWeeklyFrame(DateTime(2026, 1, 8));
    final currentStart = frame.startOf(now);
    SharedPreferences.setMockInitialValues({
      'locale': 'en',
      'payday': payday,
      'paySchedule': jsonEncode(
        PaySchedule.fourWeekly(DateTime(2026, 1, 8)).toJson(),
      ),
      'categories': jsonEncode([
        for (final c in categories()) c.toJson(),
      ]),
      'entries': jsonEncode([
        // One entry in each of the four periods ending with this one, walking
        // back 28 days at a time.
        for (final date in () {
          final dates = <DateTime>[currentStart];
          var d = currentStart;
          for (var i = 0; i < 3; i++) {
            d = frame.previous(d);
            dates.add(d);
          }
          return dates;
        }())
          Entry(
            id: 'f${date.millisecondsSinceEpoch}',
            categoryId: 'home',
            cents: 1000,
            date: date,
          ).toJson(),
      ]),
    });
    final store = await Store.open();
    expect(store.frame, isA<FourWeeklyFrame>());
    final book = store.plans;

    // Four distinct 28-day periods, each with a plan equal to the old number.
    final starts = <DateTime>[currentStart];
    var cursor = currentStart;
    for (var i = 0; i < 3; i++) {
      cursor = frame.previous(cursor);
      starts.add(cursor);
    }
    for (final c in categories()) {
      for (final start in starts) {
        expect(
          book.byPeriod[PlanBook.keyFor(c.id, start)],
          c.plannedCents,
          reason: 'no migrated plan for ${c.id} in the period of $start',
        );
      }
    }
    expect(book.byPeriod.length, starts.length * categories().length);
  });

  test('the history row and the period screen agree on the plan', () async {
    final now = DateTime.now();
    final currentStart = periodStart(now, payday);
    final store = await legacyStore(currentStart);
    final cats = store.categories;
    final rows = store.entries;
    await store.setPlan('home', currentStart, cents: 200000);
    final book = store.plans;

    final history = periodHistory(
      categories: cats,
      entries: rows,
      paydayDay: payday,
      anyDay: currentStart,
      count: 4,
      plans: book,
    );
    for (final row in history) {
      final screen = buildPeriod(
        categories: cats,
        entries: rows,
        paydayDay: payday,
        anyDay: row.start,
        plans: book,
      );
      expect(row.plannedCents, screen.plannedCents, reason: '${row.start}');
      for (var j = 0; j < row.lines.length; j++) {
        expect(row.lines[j].plannedCents, screen.lines[j].plannedCents);
        expect(row.lines[j].carriedCents, screen.lines[j].carriedCents);
      }
    }
  });
}
