import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/learn_tab.dart';
import 'package:budgetplanner/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The course one lesson at a time.
///
/// It used to be all eight lessons in one scroll with every answer button on
/// screen at once, so nothing said where you were and nothing stopped you
/// reading the answer before the question. Now the list carries the progress
/// and a lesson fills the screen.
void main() {
  Future<Store> open(WidgetTester tester, {String locale = 'en'}) async {
    SharedPreferences.setMockInitialValues({'locale': locale});
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text(locale == 'ar' ? 'الدروس' : 'Lessons'));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('the list carries the progress and opens one lesson', (
    tester,
  ) async {
    await open(tester);
    expect(find.byKey(const ValueKey('lesson-1')), findsOneWidget);
    expect(find.text('0 of $lessonCount lessons done'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lesson-1')));
    await tester.pumpAndSettle();
    // The lesson screen, not the whole course: goal page first.
    expect(find.text('Lesson 1'), findsOneWidget);
    expect(find.text('Where does my money go?'), findsOneWidget);
    expect(find.byKey(const ValueKey('lesson-progress')), findsOneWidget);
    // Walk every page: goal, 4 steps, example, mistake, try it, summary.
    for (var page = 0; page < 8; page++) {
      await tester.tap(find.byKey(const ValueKey('lesson-next')));
      await tester.pumpAndSettle();
    }
    // The answer is behind its button: the question comes first.
    expect(find.byKey(const ValueKey('answer')), findsNothing);
    await tester.scrollUntilVisible(find.text('Show answer'), 200);
    await tester.tap(find.text('Show answer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('answer')), findsOneWidget);
    expect(find.textContaining('150 dollars'), findsOneWidget);
  });

  testWidgets('next marks the lesson done and lands on the one after', (
    tester,
  ) async {
    final store = await open(tester);
    await tester.tap(find.byKey(const ValueKey('lesson-1')));
    await tester.pumpAndSettle();
    for (var page = 0; page < 8; page++) {
      await tester.tap(find.byKey(const ValueKey('lesson-next')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('lesson-next')));
    await tester.pumpAndSettle();
    expect(store.done, contains('l1'));
    expect(find.text('Lesson 2'), findsOneWidget);
    expect(find.text('Needs, wants, and saving'), findsOneWidget);
    // A new lesson starts on its goal page.
    expect(find.byKey(const ValueKey('answer')), findsNothing);
  });

  testWidgets('the last lesson ends the course and the list shows it', (
    tester,
  ) async {
    final store = await open(tester);
    await store.setDone({
      for (var i = 1; i < lessonCount; i++) 'l$i',
    });
    // The last lesson is beyond the free slice; a rewarded unlock opens it.
    await store.unlockRewardedLesson('l$lessonCount');
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('lesson-$lessonCount')),
      300,
    );
    await tester.tap(find.byKey(ValueKey('lesson-$lessonCount')));
    await tester.pumpAndSettle();
    for (var page = 0; page < 8; page++) {
      await tester.tap(find.byKey(const ValueKey('lesson-next')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Finish lesson'), findsOneWidget);
    await tester.tap(find.text('Finish lesson'));
    await tester.pumpAndSettle();
    expect(store.done.length, lessonCount);
    // Back on the list, which now reads every lesson done. The list is still
    // scrolled where it was when the last row was tapped, so scroll back up.
    await tester.scrollUntilVisible(
      find.text('$lessonCount of $lessonCount lessons done'),
      -300,
    );
    expect(find.text('$lessonCount of $lessonCount lessons done'), findsOneWidget);
    expect(find.byKey(const ValueKey('lesson-1')), findsOneWidget);
  });

  testWidgets('an Arabic lesson is laid out right to left', (tester) async {
    await open(tester, locale: 'ar');
    await tester.tap(find.byKey(const ValueKey('lesson-1')));
    await tester.pumpAndSettle();
    final direction = tester
        .widgetList<Directionality>(find.byType(Directionality))
        .map((d) => d.textDirection);
    expect(direction, contains(TextDirection.rtl));
    expect(find.text('الدرس 1'), findsOneWidget);
  });

  test('the progress line names both counts, in one direction', () {
    for (final code in kLocales) {
      final s = S(code);
      final line = s.f('done_line', {
        'done': digits(s, 2),
        'total': digits(s, 8),
      });
      // No slash: two numerals around one separator read either way in RTL.
      expect(line.contains('/'), isFalse, reason: line);
      final done = line.indexOf(digits(s, 2));
      final total = line.indexOf(digits(s, 8));
      expect(done, greaterThanOrEqualTo(0), reason: line);
      expect(total, greaterThan(done), reason: line);
    }
  });
}
