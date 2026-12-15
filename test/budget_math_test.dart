import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/budget_math.dart';

void main() {
  group('parseMoney', () {
    test('parses plain, comma and one-decimal inputs', () {
      expect(parseMoney('3000'), 300000);
      // Grouping as the app writes it parses back (edit dialogs pre-fill it).
      expect(parseMoney('1,234.56'), 123456);
      expect(parseMoney('1,234'), 123400);
      expect(() => parseMoney('12,34.56'), throwsArgumentError);
      expect(parseMoney('1234,56'), 123456);
      expect(parseMoney('7.5'), 750);
      expect(parseMoney('0.01'), 1);
    });
    test('rejects bad input', () {
      expect(() => parseMoney(''), throwsArgumentError);
      expect(() => parseMoney('12.345'), throwsArgumentError);
      expect(() => parseMoney('abc'), throwsArgumentError);
      expect(() => parseMoney('99999999.99'), throwsArgumentError);
    });
  });

  group('parsePercent', () {
    test('parses to hundredths of a percent', () {
      expect(parsePercent('50'), 5000);
      expect(parsePercent('12.5'), 1250);
      expect(parsePercent('0.25'), 25);
      expect(parsePercent('100'), 10000);
    });
    test('rejects out of range and bad input', () {
      expect(() => parsePercent('100.01'), throwsArgumentError);
      expect(() => parsePercent('-5'), throwsArgumentError);
      expect(() => parsePercent('x'), throwsArgumentError);
    });
  });

  group('budget', () {
    test('closed 50/30/20 sample on 3000', () {
      final r = budget(300000, 5000, 3000, 2000);
      expect(r.needsCents, 150000);
      expect(r.wantsCents, 90000);
      expect(r.savingsCents, 60000);
      expect(r.sumCents, 300000);
      expect(r.yearlySavingsCents, 720000);
    });
    test('percents must sum to exactly 100', () {
      expect(() => budget(300000, 5000, 3000, 1999), throwsArgumentError);
      expect(() => budget(300000, 5000, 3000, 2001), throwsArgumentError);
      expect(() => budget(0, 5000, 3000, 2000), throwsArgumentError);
      expect(() => budget(300000, -100, 5100, 5000), throwsArgumentError);
    });
    test('rounding artifact: thirds of 1000.01 do not recompose', () {
      // 1000.01 split 33.33 / 33.33 / 33.34
      final r = budget(100001, 3333, 3333, 3334);
      expect(r.needsCents, 33330);
      expect(r.wantsCents, 33330);
      expect(r.savingsCents, 33340);
      // 100001 = 33330 + 33330 + 33341 exact; the rounded sum is one cent short.
      expect(r.sumCents, 100000);
      expect(r.sumCents, 100000); // one cent under income, visible via sum row
    });
    test('halves round up', () {
      // 0.01 income, 50% = 0.005 -> 1 cent
      final r = budget(1, 5000, 2500, 2500);
      expect(r.needsCents, 1);
      expect(r.sumCents, 1);
    });
    test('property: each share is within one cent of the exact share', () {
      for (final income in [1, 7, 999, 1234567, 300000, 1000001]) {
        for (final p in [3333, 5000, 2500, 1, 9999]) {
          final r = budget(income, p, 10000 - p, 0);
          final exact = income * p / 10000;
          expect((r.needsCents - exact).abs(), lessThanOrEqualTo(0.5));
          expect(r.sumCents, lessThanOrEqualTo(income + 2));
        }
      }
    });
    test('money formatting', () {
      expect(money(150000), '1500.00');
      expect(money(5), '0.05');
      expect(money(123456), '1234.56');
      expect(money(-50), '-0.50');
      expect(money(-150), '-1.50');
    });
  });
}
