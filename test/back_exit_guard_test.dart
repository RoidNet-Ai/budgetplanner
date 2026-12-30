// Guard for Muhammad's all-apps rule (2026-12-29): Android back on home
// is double-press to exit, with no exceptions. First press shows the
// notice in the current language and stays; a second press within
// 2 seconds exits; back from another tab returns home first; back in a
// wizard or subpage steps back normally and never exits. If any part of
// that is removed, this file fails CI.
import 'dart:io';

import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/learn_tab.dart';
import 'package:budgetplanner/features/onboarding_page.dart';
import 'package:budgetplanner/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the shell, wizards and notice are wired in the source', () {
    String read(String path) => File(path).readAsStringSync();
    final home = read('lib/features/home_page.dart');
    expect(home, contains('PopScope'), reason: 'shell-level PopScope');
    expect(home, contains('canPop: false'));
    final helper = read('lib/core/double_back_exit.dart');
    expect(helper, contains('SystemNavigator.pop'));
    expect(helper, contains('press_back_again_to_exit'));
    expect(helper, contains('Duration(seconds: 2)'));
    expect(read('lib/features/onboarding_page.dart'), contains('PopScope'));
    expect(read('lib/features/learn_tab.dart'), contains('PopScope'));
    expect(read('lib/features/add_expense.dart'), contains('PopScope'));
    expect(S('en').t('press_back_again_to_exit'), 'Press back again to exit');
    expect(S('ar').t('press_back_again_to_exit'), 'اضغط مرة ثانية للخروج');
  });

  Future<List<String>> mockPlatform(WidgetTester tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return calls;
  }

  testWidgets('home: first back shows the notice and stays, second exits', (
    tester,
  ) async {
    final calls = await mockPlatform(tester);
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets('home in Arabic shows the Arabic notice', (tester) async {
    await mockPlatform(tester);
    SharedPreferences.setMockInitialValues({'locale': 'ar'});
    final store = await Store.open();
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('اضغط مرة ثانية للخروج'), findsOneWidget);
  });

  testWidgets('back from another tab returns home first, never exits', (
    tester,
  ) async {
    final calls = await mockPlatform(tester);
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(S('en').t('safe_today')), findsWidgets);
    expect(find.text('Press back again to exit'), findsNothing);
    expect(calls, isNot(contains('SystemNavigator.pop')));
  });

  testWidgets('back in a pushed subpage pops it, never exits', (
    tester,
  ) async {
    final calls = await mockPlatform(tester);
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            const Scaffold(body: Center(child: Text('subpage-marker'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('subpage-marker'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('subpage-marker'), findsNothing);
    expect(calls, isNot(contains('SystemNavigator.pop')));
  });

  testWidgets('back in a lesson steps back one page, then leaves', (
    tester,
  ) async {
    final calls = await mockPlatform(tester);
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await tester.pumpWidget(
      MaterialApp(
        home: LessonPage(s: S('en'), store: store, number: 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lesson-next')));
    await tester.pumpAndSettle();
    expect(find.text(S('en').t('lesson_goal')), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(S('en').t('lesson_goal')), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
  });

  testWidgets('back in the onboarding wizard steps back one page', (
    tester,
  ) async {
    final calls = await mockPlatform(tester);
    await tester.pumpWidget(
      MaterialApp(home: OnboardingPage(s: S('en'), onDone: () {})),
    );
    await tester.pumpAndSettle();
    expect(find.text(S('en').t('onb_step1_title')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text(S('en').t('onb_step2_title')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(S('en').t('onb_step1_title')), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
  });
}
