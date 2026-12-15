import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/date_label.dart';

/// Latin digits (0-9) always, Arabic included (Muhammad, 2026-12-15).
/// Money, counts and dates on an Arabic screen read exactly as they do
/// in English; Arabic-Indic digits never reach the screen.
void main() {
  final arabicIndic = RegExp('[\\u0660-\\u0669]');

  test('Arabic money and counts are Latin digits', () {
    final ar = S('ar');
    expect(ar.money(150000), '1,500.00');
    expect(ar.money(1250), '12.50');
    expect(ar.money(-500), '-5.00');
    expect(ar.digits(25), '25');
    expect(ar.digits(2026), '2026');
    expect(
      ar.f('safe_today_note', {'days': 9}),
      isNot(contains(arabicIndic)),
    );
    expect(dateLabel(ar, DateTime(2026, 12, 25)), contains('25'));
    expect(dateLabel(ar, DateTime(2026, 12, 25)), isNot(contains(arabicIndic)));
  });

  test('Arabic-Indic input is converted to Latin, never kept', () {
    // U+0662 U+0665 is the Arabic-Indic spelling of 25.
    expect(S('ar').digits('\\u0662\\u0665'), '25');
  });

  test('no Arabic string in the table carries Arabic-Indic digits', () {
    // Every key resolves in Arabic; the rendered value of each must be
    // free of Arabic-Indic digits. Template placeholders are inert here.
    for (final key in S.debugKeys('ar')) {
      final value = S('ar').t(key);
      expect(
        arabicIndic.hasMatch(value),
        isFalse,
        reason: 'Arabic string $key carries Arabic-Indic digits: $value',
      );
    }
  });
}
