import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/budget_math.dart';
import 'package:budgetplanner/core/debt.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/learn_tab.dart' show lessonCount;

/// Two lessons state arithmetic: thirteen paydays a year on a four-weekly
/// schedule, and a debt of 1,200.00 at 12 per cent paying 110.00 a month
/// clearing in 12 months for 77.11 of interest. Those numbers are typed into a
/// string table, and a string table cannot compute. If the debt model or the
/// yearly multiplier ever changes, the lesson would keep teaching the old
/// answer with no test to notice.
///
/// So the numbers are read back out of the copy the person sees and compared
/// with the model, in both languages, including the Arabic-Indic digits.
void main() {
  const debt = Debt(
    id: 'lesson',
    name: 'lesson',
    principalCents: 120000,
    annualBps: 1200,
    paymentCents: 11000,
  );

  test('the debt lesson teaches the numbers the debt model produces', () {
    final p = payoff(debt);
    final months = schedule(debt);
    final last = months.last.paymentCents;

    final en = S('en');
    final ar = S('ar');

    // The model first, then the copy against it.
    expect(p.months, 12);
    expect(p.interestCents, 7711);
    expect(last, 6711);

    for (final s in [en, ar]) {
      final body = s.t('l12_b');
      final answer = s.t('l12_a');
      // The copy writes thousands with a comma; the money formatter does not.
      // Read the copy the way a person does and compare the digits.
      String flat(String text) => text.replaceAll(',', '');
      expect(flat(body), contains(s.money(debt.principalCents)),
          reason: 'the principal the lesson states is not the one computed');
      expect(flat(body), contains(s.money(debt.paymentCents)),
          reason: 'the payment the lesson states is not the one computed');
      for (final text in [body, answer]) {
        expect(flat(text), contains(s.money(p.interestCents)),
            reason: 'the interest the lesson states is not the one computed');
      }
      expect(flat(answer), contains(s.money(last)),
          reason: 'the last payment the lesson states is not the one computed');
      // The rate as a whole percent, in each language's own digits.
      final rate = '${debt.annualBps ~/ 100}';
      final written = s.code == 'ar'
          ? rate.split('').map((c) => '٠١٢٣٤٥٦٧٨٩'[int.parse(c)]).join()
          : rate;
      expect(body, contains(written),
          reason: 'the rate the lesson states is not the one computed');
    }
  });

  test('the four-weekly lesson teaches the payday count the calendar gives',
      () {
    // 52 weeks is thirteen four-week periods. Computed here rather than typed,
    // so the lesson cannot drift from the arithmetic it explains.
    const weeksInYear = 52;
    const weeksPerPeriod = 4;
    final paydays = weeksInYear ~/ weeksPerPeriod;
    expect(paydays, 13);

    // The yearly multiplier is the planner's own, read off a real calculation
    // rather than retyped: twelve months of savings from one month's figure.
    final oneMonth = budget(300000, 5000, 3000, 2000);
    expect(oneMonth.yearlySavingsCents, oneMonth.savingsCents * 12);
    const yearlyMonths = 12;

    // Both languages spell these counts as words in a sentence, so the words
    // are mapped from the computed number: change the arithmetic and the map
    // has no entry for the new answer.
    const words = {
      13: ('thirteen', 'ثلاثة عشر'),
      12: ('twelve', 'اثني عشر'),
    };
    expect(words.containsKey(paydays), isTrue,
        reason: 'the lesson has no word for $paydays paydays');
    expect(words.containsKey(yearlyMonths), isTrue);

    for (final (s, thirteen, twelve) in [
      (S('en'), words[paydays]!.$1, words[yearlyMonths]!.$1),
      (S('ar'), words[paydays]!.$2, words[yearlyMonths]!.$2),
    ]) {
      final body = s.t('l11_b');
      final answer = s.t('l11_a');
      expect(body, contains(thirteen),
          reason: 'the lesson does not state the payday count');
      expect(answer, contains(thirteen),
          reason: 'the answer does not state the payday count');
      expect(body, contains(twelve),
          reason: 'the lesson must keep saying the yearly reading is twelve '
              'months, because that is what the planner multiplies by');
    }
  });

  test('the course counts the lessons it has', () {
    expect(lessonCount, 12);
    for (final s in [S('en'), S('ar')]) {
      final intro = s.t('course_intro');
      // The word for the count, in each language, bound to lessonCount.
      final word = s.code == 'ar' ? 'اثنا عشر' : 'Twelve';
      expect(intro, contains(word),
          reason: 'the course intro does not state $lessonCount lessons');
    }
  });
}
