import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/budget_math.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/strings.dart';

/// The pay-period arithmetic, checked without a screen.
///
/// Three behaviours decide whether the numbers on the screen are honest:
/// which period a date belongs to when the payday is not the first, whether
/// unspent money carries, and what an overspent category does at the boundary.
///
/// What this cannot see: anything about the drawing. The frame is the check for
/// that.
void main() {
  placeholderGuard();
  moneyDigitsGuard();
  pluralGuard();
  // Defined below and never called until Dec 13 2026, so its nine assertions had never run.
  arabicDigitsInputGuard();

  const food = Category(
    id: 'food',
    nameEn: 'Food',
    nameAr: 'طعام',
    plannedCents: 50000, // 500.00
  );

  test('a payday on the 25th puts the 24th in the period before', () {
    // Payday 25 January 2027. The 24th is still the December period.
    final before = periodStart(DateTime(2027, 1, 24), 25);
    expect(before, DateTime(2026, 12, 25));
    final on = periodStart(DateTime(2027, 1, 25), 25);
    expect(on, DateTime(2027, 1, 25));
    expect(periodEnd(on, 25), DateTime(2027, 2, 25));
  });

  test('a payday past the 28th is held at 28, visibly, not silently', () {
    expect(clampPayday(31), 28);
    expect(clampPayday(0), 1);
    // February has no 30th; the period still starts on the 28th rather than
    // sliding to March.
    expect(periodStart(DateTime(2027, 2, 28), 30), DateTime(2027, 2, 28));
  });

  test('unspent money carries into the next period', () {
    final entries = [
      Entry(
        id: 'a',
        categoryId: 'food',
        cents: 20000,
        date: DateTime(2027, 1, 5),
      ),
    ];
    final january = buildPeriod(
      categories: const [food],
      entries: entries,
      paydayDay: 1,
      anyDay: DateTime(2027, 1, 15),
    );
    expect(january.lines.single.spentCents, 20000);
    expect(january.lines.single.availableCents, 30000);

    final february = buildPeriod(
      categories: const [food],
      entries: entries,
      paydayDay: 1,
      anyDay: DateTime(2027, 2, 10),
    );
    // February planned another 500.00 on top of the 300.00 that was left.
    expect(february.lines.single.carriedCents, 30000);
    expect(february.lines.single.availableCents, 80000);
  });

  test('an overspent category carries a negative balance and says so', () {
    final entries = [
      Entry(
        id: 'a',
        categoryId: 'food',
        cents: 60000,
        date: DateTime(2027, 1, 5),
      ),
    ];
    final january = buildPeriod(
      categories: const [food],
      entries: entries,
      paydayDay: 1,
      anyDay: DateTime(2027, 1, 20),
    );
    expect(january.lines.single.availableCents, -10000);
    expect(january.lines.single.overspent, isTrue);
    expect(january.overspentCount, 1);
    // The bar reports the plan as fully used rather than running past its end.
    expect(january.usedPercent, 100);

    final february = buildPeriod(
      categories: const [food],
      entries: entries,
      paydayDay: 1,
      anyDay: DateTime(2027, 2, 10),
    );
    expect(february.lines.single.carriedCents, -10000);
    expect(february.lines.single.availableCents, 40000);
    expect(february.overspentCount, 0);
  });

  test('with no entries every category starts at zero, not at a guess', () {
    final view = buildPeriod(
      categories: const [food],
      entries: const [],
      paydayDay: 25,
      anyDay: DateTime(2027, 3, 3),
    );
    expect(view.lines.single.carriedCents, 0);
    expect(view.lines.single.availableCents, 50000);
    expect(view.start, DateTime(2027, 2, 25));
    expect(view.end, DateTime(2027, 3, 25));
  });

  test('spending after the period end does not count in it', () {
    final entries = [
      Entry(
        id: 'a',
        categoryId: 'food',
        cents: 10000,
        date: DateTime(2027, 3, 25),
      ),
    ];
    final view = buildPeriod(
      categories: const [food],
      entries: entries,
      paydayDay: 25,
      anyDay: DateTime(2027, 3, 20),
    );
    expect(view.spentCents, 0);
    expect(view.availableCents, 50000);
  });
}

void pluralGuard() {
  test('the overspent count agrees with its noun in Arabic', () {
    final s = S('ar');
    String line(int n) =>
        '${s.t('overspent_prefix')} '
        '${s.arabicCount(n, one: s.t('over_one'), two: s.t('over_two'), few: s.t('over_few'), many: s.t('over_many'))}';
    expect(line(1), 'تجاوزت فئة واحدة');
    expect(line(2), 'تجاوزت فئتان');
    expect(line(3), 'تجاوزت 3 فئات');
    expect(line(11), 'تجاوزت 11 فئة');
    expect(line(103), 'تجاوزت 103 فئات');
    expect(line(111), 'تجاوزت 111 فئة');
  });
}

/// A placeholder that never gets filled prints as itself, in braces, and looks
/// like a font problem on the screen. This checks the strings the period screen
/// composes with, using the keys it actually passes.
void placeholderGuard() {
  test('no period string keeps a placeholder after formatting', () {
    final s = S('ar');
    final composed = [
      s.f('planned_spent', {'spent': '3400.00', 'total': '4000.00'}),
      s.f('line_plan', {'planned': '1800.00'}),
      s.f('line_spent', {'spent': '1800.00'}),
      s.f('line_carried', {'carried': '0.00'}),
      s.f('payday_on', {'day': '25'}),
      s.f('over_few', {'count': '3'}),
    ];
    expect(composed, isNotEmpty, reason: 'the subject of this test must not be empty, or it passes over nothing');
    for (final text in composed) {
      expect(text.contains('{'), isFalse, reason: text);
      expect(text.contains('}'), isFalse, reason: text);
    }
  });
}

void moneyDigitsGuard() {
  test('money follows the digits and the separator of its locale', () {
    final ar = S('ar');
    final en = S('en');
    expect(ar.money(60000), '600.00');
    expect(ar.money(-10000), '-100.00');
    expect(ar.money(340000), '3,400.00');
    expect(en.money(60000), '600.00');
    expect(en.money(-10000), '-100.00');
    // Five figures is where grouping stops being decoration: 1234567 read as
    // digits is a number a person has to count.
    expect(en.money(1234567), '12,345.67');
    expect(ar.money(1234567), '12,345.67');
    expect(en.money(100000), '1,000.00');
    expect(ar.money(100000), '1,000.00');
    // The group separator is not the decimal separator, in either language.
    expect(ar.money(1234567).contains('\u066C'), isTrue);
    expect(ar.money(1234567).contains('\u066B'), isTrue);
    // The separator is the Arabic one, not a full stop: between Arabic-Indic
    // digits a full stop ends the sentence.
    expect(ar.money(60000).contains('\u066B'), isTrue);
    expect(ar.money(60000).contains('.'), isFalse);
  });
}

void arabicDigitsInputGuard() {
  test('Arabic-Indic input parses to the same cents as Latin input', () {
    expect(parseMoney('3000.00'), parseMoney('3000.00'));
    expect(parseMoney('3000.00'), 300000);
    expect(parseMoney('125'), 12500);
    expect(parsePercent('50'), 5000);
    expect(parsePercent('12.5'), 1250);
    // U+066C thousands separator and the Arabic comma are accepted too.
    expect(parseMoney('3,000.50'), 300050);
    expect(parseMoney('12،5'), 1250);
    // Latin input still works unchanged.
    expect(parseMoney('3000,00'), 300000);
  });
}
