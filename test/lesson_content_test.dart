import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/learn_tab.dart' show lessonCount;
import 'package:flutter_test/flutter_test.dart';

/// Lessons must be real lessons, not one line. Muhammad's verdict on
/// 1.0.1+5: "one line is a lesson? what is this silly lesson" — he was
/// right. Every lesson now has a goal, 4 steps, a real example with
/// numbers, a common mistake, one action inside the app, a summary and
/// a question, in simple Arabic and simple English.
void main() {
  const parts = [
    't',
    'goal',
    's1',
    's2',
    's3',
    's4',
    'b',
    'mistake',
    'try',
    'sum',
    'q',
    'a',
  ];

  int words(String text) =>
      text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  test('every lesson is a full lesson in both languages', () {
    for (final code in kLocales) {
      final s = S(code);
      final minTotal = code == 'ar' ? 150 : 180;
      for (var i = 1; i <= lessonCount; i++) {
        var total = 0;
        for (final part in parts) {
          final text = s.t('l${i}_$part');
          expect(text, isNot('l${i}_$part'), reason: '$code lesson $i $part');
          expect(text.trim().length, greaterThan(part == 't' ? 3 : 10),
              reason: '$code lesson $i $part too short: $text');
          total += words(text);
        }
        expect(total, greaterThanOrEqualTo(minTotal),
            reason: '$code lesson $i has $total words, minimum $minTotal');
        for (final step in ['s1', 's2', 's3', 's4']) {
          expect(words(s.t('l${i}_$step')), greaterThanOrEqualTo(12),
              reason: '$code lesson $i $step is not a real step');
        }
        // The example carries real numbers with a currency.
        expect(RegExp(r'[0-9]').hasMatch(s.t('l${i}_b')), isTrue,
            reason: '$code lesson $i example has no numbers');
      }
    }
  });

  test('no Arabic-Indic digits and no visible phone number in any string',
      () {
    final arabicIndic = RegExp(r'[\u0660-\u0669]');
    final phone = RegExp(r'\+\d[\d ]{7,}\d');
    for (final code in kLocales) {
      final s = S(code);
      for (final key in S.debugKeys(code)) {
        final text = s.t(key);
        expect(arabicIndic.hasMatch(text), isFalse,
            reason: '$code $key has Arabic-Indic digits: $text');
        expect(phone.hasMatch(text), isFalse,
            reason: '$code $key shows a phone number: $text');
      }
    }
  });

  test('simple language: no jargon in user strings', () {
    const banned = [
      'heuristic',
      'artifact',
      'cash-flow',
      'cash flow',
      'snowball',
      'avalanche',
      'استرشادية',
      'تدفق نقدي',
      'كرة الثلج',
      'الانهيار',
    ];
    for (final code in kLocales) {
      final s = S(code);
      for (final key in S.debugKeys(code)) {
        final text = s.t(key).toLowerCase();
        for (final word in banned) {
          expect(text.contains(word), isFalse,
              reason: '$code $key contains jargon "$word"');
        }
      }
    }
  });
}
