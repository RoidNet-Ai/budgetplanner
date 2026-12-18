import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/billing.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/features/learn_tab.dart';
import 'package:budgetplanner/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    Billing.isPro.value = false;
    Billing.configured = false;
  });

  test('free slice is 35% per section, capped at 100', () {
    expect(Billing.freeLessonCount(12), 4);
    expect(freeLessonCount, 4);
    expect(Billing.freeLessonCount(1000), 100);
    expect(Billing.freeLessonCount(0), 0);
  });

  // The public SDK keys are built into IAPConfig, so a plain start() is
  // configured even in tests; RevenueCat then cannot initialise (no store
  // platform behind flutter test) and that failure must not open the gate.
  // Asserting configured==false here was the stale assumption that broke
  // CI when the keys were built in; the contract is the gate, not the key.
  test('gate is fail-closed when RevenueCat cannot start, free stays open',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await Billing.start(store);
    expect(Billing.isPro.value, isFalse);
    expect(Billing.gating, isTrue);
    expect(lessonOpen(store, 1), isTrue);
    expect(lessonOpen(store, 4), isTrue);
    expect(lessonOpen(store, 5), isFalse);
    expect(lessonOpen(store, 12), isFalse);
    await store.unlockRewardedLesson('l5');
    expect(lessonOpen(store, 5), isTrue);
    expect(lessonOpen(store, 6), isFalse);
  });

  test('gate is fail-closed with no RevenueCat key at all', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await Billing.start(store, keyOverride: '');
    expect(Billing.configured, isFalse);
    expect(Billing.isPro.value, isFalse);
    expect(Billing.gating, isTrue);
    expect(lessonOpen(store, 1), isTrue);
    expect(lessonOpen(store, 4), isTrue);
    expect(lessonOpen(store, 5), isFalse);
    expect(lessonOpen(store, 12), isFalse);
  });

  test('cached entitlement unlocks even when billing cannot start',
      () async {
    SharedPreferences.setMockInitialValues({'is_premium': true});
    final store = await Store.open();
    await Billing.start(store, keyOverride: '');
    expect(Billing.configured, isFalse);
    expect(Billing.isPro.value, isTrue);
    expect(Billing.gating, isFalse);
    expect(lessonOpen(store, 12), isTrue);
  });

  testWidgets('onboarding once, paywall then welcome once, then home', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await tester.pumpWidget(BudgetPlanner(store: store, firstRunFlow: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('paywall-close')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-start')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paywall-unavailable')), findsOneWidget);
    // Subscription transparency on the paywall, and the phone number
    // is never displayed as text (WhatsApp button only, in Settings).
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('paywall-manage-subscription')),
      200,
    );
    expect(
      find.byKey(const ValueKey('paywall-manage-subscription')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('paywall-subscription-terms')),
      findsOneWidget,
    );
    expect(find.textContaining('+90'), findsNothing);
    // Closing the first paywall (X here; Continue free is covered in
    // upgrade_flow_test) shows the welcome offer once.
    await tester.tap(find.byKey(const ValueKey('paywall-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paywall-welcome-title')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('paywall-continue-free')));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsWidgets);
    expect(store.onboardingSeen, isTrue);
    expect(store.paywallShown, isTrue);
    // Second launch: no onboarding, no automatic paywall.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(BudgetPlanner(store: store, firstRunFlow: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-title')), findsNothing);
    expect(find.byKey(const ValueKey('paywall-close')), findsNothing);
    expect(find.text('Today'), findsWidgets);
  });

  testWidgets('locked lesson shows lock and rewarded button, not content',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lessons'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lesson-free-line')), findsOneWidget);
    expect(find.text('4 of 12 lessons are free'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('lesson-5')),
      200,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('lesson-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lesson-5')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lesson-locked')), findsOneWidget);
    expect(find.byKey(const ValueKey('lesson-rewarded')), findsOneWidget);
    expect(find.byKey(const ValueKey('lesson-open-pro')), findsOneWidget);
    // Lesson 5 content must not leak behind the lock.
    expect(find.text('Bills first, no surprises'), findsOneWidget);
    expect(find.byKey(const ValueKey('lesson-body')), findsNothing);
  });

  test('corrupt stored JSON does not crash the store', () async {
    SharedPreferences.setMockInitialValues({
      'categories': 'not json',
      'entries': '[{"bad":1},{"id":"e1","cat":"food","cents":500,"date":"2026-12-01T00:00:00.000"}]',
      'bills': '{"oops":true}',
      'debts': '[42]',
      'plans': '[]',
      'paySchedule': '{"cycle":"nope"}',
      'bonusAmounts': '{"2026-12-01":"x","2026-12-02":700}',
    });
    final store = await Store.open();
    expect(store.categories, isNotEmpty);
    expect(store.entries.length, 1);
    expect(store.bills, isEmpty);
    expect(store.debts, isEmpty);
    expect(store.plans, isNotNull);
    expect(store.paySchedule.dayOfMonth, 1);
    expect(store.bonusAmounts, {'2026-12-02': 700});
    expect(store.frame, isNotNull);
  });

  test('paid bill key separates four-weekly periods in one month', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    final first = DateTime(2026, 12, 1);
    final second = DateTime(2026, 12, 29);
    await store.setBillPaid(first, 'rent', true);
    expect(store.isBillPaid(first, 'rent'), isTrue);
    expect(store.isBillPaid(second, 'rent'), isFalse);
  });
}
