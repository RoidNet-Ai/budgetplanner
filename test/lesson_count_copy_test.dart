import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/learn_tab.dart' show lessonCount;

/// The course screen tells the reader how many lessons there are. That sentence
/// is typed into a string table, and nothing tied it to the constant the app
/// actually loops over, so adding or removing a lesson would leave the screen
/// describing a course it does not have.
///
/// Both languages are read as the person reads them. The Arabic sentence spells
/// the number as a word, and a numeral there would be wrong twice over: "8 دروس"
/// puts a digit in a sentence whose noun form is chosen by the number, which is
/// the defect this file also guards.
void main() {
  const words = {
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
    'واحد': 1,
    'اثنان': 2,
    'اثنين': 2,
    'ثلاثة': 3,
    'أربعة': 4,
    'خمسة': 5,
    'ستة': 6,
    'سبعة': 7,
    'ثمانية': 8,
    'تسعة': 9,
    'عشرة': 10,
    'أحد عشر': 11,
    'اثنا عشر': 12,
  };

  int? stated(String text, RegExp pattern) {
    final match = pattern.firstMatch(text);
    if (match == null) return null;
    final digits = match.group(1);
    if (digits != null) return int.parse(digits);
    return words[match.group(2)?.trim().toLowerCase()];
  }

  test('the English course intro states the number of lessons the app has', () {
    final intro = S('en').t('course_intro');
    final count = stated(
      intro,
      RegExp(r'(\d+)\s+original|([A-Za-z]+)\s+original'),
    );
    expect(count, isNotNull, reason: 'the intro no longer says how many: $intro');
    expect(count, lessonCount);
  });

  test('the Arabic course intro states the same number, as a word', () {
    final intro = S('ar').t('course_intro');
    // After eleven the Arabic noun is singular accusative: "اثنا عشر درسًا",
    // not "اثنا عشر دروس". The guard reads both forms, because the grammar
    // changes with the count and the copy has to stay correct either way.
    final count = stated(
      intro,
      RegExp(r'(\d+)\s+(?:دروس|درسًا|درسا)|([\u0600-\u06FF ]+?)\s+(?:دروس|درسًا|درسا)'),
    );
    expect(count, isNotNull, reason: 'the intro no longer says how many: $intro');
    expect(count, lessonCount);
    // A digit in this sentence would also pick the wrong noun form.
    expect(RegExp(r'[0-9\u0660-\u0669]').hasMatch(intro), isFalse, reason: intro);
  });
}
