import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/budget_math.dart';
import 'package:budgetplanner/features/learn_tab.dart' show lessonCount;

/// The store copy states numbers that the code also holds: the worked sample
/// (income, the three percents, and the three shares they produce) and the
/// number of lessons. Nothing compared them, so a change to the split maths or
/// a new lesson would leave the listing describing an older app.
///
/// The sample is recomputed here with the app's own budget() and money(), and
/// the copy's figures are read out of its own sentence. A sentence that stops
/// matching fails rather than skipping.
///
/// What this cannot see: prose claims that carry no figure, and the short
/// description and title files, which hold no numbers today.
void main() {
  const copies = {
    'en': 'fastlane/metadata/android/en-US/full_description.txt',
    'ar': 'fastlane/metadata/android/ar/full_description.txt',
  };

  // The words this gate knows for the lesson count. A word it does not know is
  // a failure, not a skip, so the copy cannot drift out of reach.
  const numberWords = {
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'اثنا عشر': 12,
    'واحد': 1,
    'اثنان': 2,
    'ثلاثة': 3,
    'أربعة': 4,
    'خمسة': 5,
    'ستة': 6,
    'سبعة': 7,
    'ثمانية': 8,
    'تسعة': 9,
    'عشرة': 10,
  };

  // Either digit system: the English copy states 3,000.00 and the Arabic copy
  // states 3000.00. A gate that only knows Latin digits would quietly stop
  // reading the Arabic sentence.
  final moneyToken = RegExp(
    r'(?:[0-9\u0660-\u0669]{1,3}(?:[,\u066C][0-9\u0660-\u0669]{3})+|[0-9\u0660-\u0669]+)[.\u066B][0-9\u0660-\u0669]{2}',
  );

  int centsOf(String token) =>
      parseMoney(token.replaceAll(',', '').replaceAll('\u066C', ''));

  for (final entry in copies.entries) {
    final lang = entry.key;
    final text = File(entry.value).readAsStringSync();

    test('the $lang sample figures are what the app computes', () {
      final figures = moneyToken
          .allMatches(text)
          .map((m) => m.group(0)!)
          .toList();
      // Income, then the three shares, in the order the sentence gives them.
      expect(
        figures.length,
        greaterThanOrEqualTo(4),
        reason: 'the $lang copy no longer carries the worked sample',
      );
      final income = centsOf(figures[0]);
      final result = budget(income, 5000, 3000, 2000);
      // Compared in cents, so the copy may state its figures in either digit
      // system and the check still reads them.
      final expected = [
        result.needsCents,
        result.wantsCents,
        result.savingsCents,
      ];
      final stated = figures.skip(1).take(3).map(centsOf);
      expect(
        stated.toList(),
        expected,
        reason: 'the $lang copy states shares the maths does not produce',
      );
    });

    test('the $lang lesson count is the count the app teaches', () {
      // The Arabic noun changes form with the count: "عشرة دروس" but
      // "اثنا عشر درسًا". A two-word Arabic number is read as one count.
      final word = RegExp(
        r'(?:(\d+)|([A-Za-z\u0600-\u06FF]+(?:\s+[A-Za-z\u0600-\u06FF]+)?))'
        r'\s+(?:original|دروس|درسًا|درسا)',
      ).firstMatch(text);
      expect(
        word,
        isNotNull,
        reason: 'the $lang copy no longer says how many lessons there are',
      );
      final digits = word!.group(1);
      final asWord = word.group(2);
      // The pattern takes up to two words before the noun, so a sentence like
      // "gives you Twelve original lessons" hands over "you Twelve". The count
      // is the last word of what it caught; the two-word form is still tried
      // first because Arabic counts are two words ("اثنا عشر").
      var stated = digits != null
          ? int.parse(digits)
          : numberWords[asWord?.toLowerCase()];
      if (stated == null && asWord != null && RegExp(r'\s').hasMatch(asWord)) {
        stated = numberWords[asWord.split(RegExp(r'\s+')).last.toLowerCase()];
      }
      expect(
        stated,
        isNotNull,
        reason: 'this gate does not know the number word "$asWord"',
      );
      expect(stated, lessonCount);
    });
  }
}
