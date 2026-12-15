import 'package:budgetplanner/core/billing.dart';
import 'package:budgetplanner/core/config/iap_config.dart';
import 'package:budgetplanner/core/daily_budget.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The 1.0.1 daily-home flow: onboarding steps, paywall then welcome
/// offer, safe-to-spend home, two-step expense, goal gate, forecast lock.
void main() {
  setUp(() {
    Billing.isPro.value = false;
    Billing.configured = false;
  });

  test('welcome offering sells discount ids, never the regulars', () {
    expect(IAPConfig.welcomeProductIds, [
      IAPConfig.weeklyId,
      IAPConfig.monthlyId,
      IAPConfig.yearlyDiscountId,
      IAPConfig.lifetimeDiscountId,
    ]);
    expect(
      IAPConfig.welcomeProductIds.contains(IAPConfig.yearlyId),
      isFalse,
    );
    expect(
      IAPConfig.welcomeProductIds.contains(IAPConfig.lifetimeId),
      isFalse,
    );
    expect(
      IAPConfig.productIdsFor(IAPConfig.welcomeOfferingId),
      IAPConfig.welcomeProductIds,
    );
    expect(
      IAPConfig.productIdsFor(IAPConfig.defaultOfferingId),
      IAPConfig.productIds,
    );
  });

  testWidgets(
    'onboarding steps, paywall, welcome on close, then daily home',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = await Store.open();
      tester.view.physicalSize = const Size(1290, 2796);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(BudgetPlanner(store: store, firstRunFlow: true));
      await tester.pumpAndSettle();
      // Step 1: value. No paywall during onboarding.
      expect(find.byKey(const ValueKey('onboarding-title')), findsOneWidget);
      expect(find.byKey(const ValueKey('paywall-close')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('onboarding-next')));
      await tester.pumpAndSettle();
      // Step 2: payday and currency, skippable.
      expect(find.byKey(const ValueKey('onboarding-skip')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('onboarding-payday-25')));
      await tester.tap(find.byKey(const ValueKey('onboarding-next')));
      await tester.pumpAndSettle();
      expect(store.paydayDay, 25);
      // Step 3: ready.
      await tester.tap(find.byKey(const ValueKey('onboarding-start')));
      await tester.pumpAndSettle();
      // First paywall.
      expect(find.byKey(const ValueKey('paywall-title')), findsOneWidget);
      expect(find.byKey(const ValueKey('paywall-unavailable')), findsOneWidget);
      // Closing it shows the welcome offer immediately.
      await tester.ensureVisible(
        find.byKey(const ValueKey('paywall-continue-free')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('paywall-continue-free')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('paywall-welcome-title')),
        findsOneWidget,
      );
      expect(store.welcomePaywallShown, isTrue);
      // Closing the welcome offer goes home: the daily number leads.
      await tester.tap(find.byKey(const ValueKey('paywall-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('safe-today-amount')), findsOneWidget);
      expect(find.text('Today'), findsWidgets);
      expect(find.byKey(const ValueKey('today-add-expense')), findsOneWidget);
      // Second launch: no onboarding, no paywall pair again.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(BudgetPlanner(store: store, firstRunFlow: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('onboarding-title')), findsNothing);
      expect(find.byKey(const ValueKey('paywall-close')), findsNothing);
      expect(find.byKey(const ValueKey('safe-today-amount')), findsOneWidget);
    },
  );

  testWidgets('add expense is amount then category then saved', (tester) async {
    SharedPreferences.setMockInitialValues({
      'onboardingSeen': true,
      'paywallShown': true,
      'welcomePaywallShown': true,
    });
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('today-add-expense')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('add-expense-amount')),
      '12.50',
    );
    await tester.tap(find.byKey(const ValueKey('add-expense-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-expense-category-food')));
    await tester.pumpAndSettle();
    expect(store.entries.single.cents, 1250);
    expect(store.entries.single.categoryId, 'food');
  });

  testWidgets('second goal is Pro-gated, first goal stays usable', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'onboardingSeen': true,
      'paywallShown': true,
      'welcomePaywallShown': true,
    });
    final store = await Store.open();
    await store.setGoals(const [
      SavingsGoal(
        id: 'g1',
        name: 'Trip',
        targetCents: 300000,
        savedCents: 100000,
      ),
    ]);
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Savings goals'), 300);
    await tester.tap(find.text('Savings goals'));
    await tester.pumpAndSettle();
    expect(find.text('Trip'), findsOneWidget);
    // Existing goal can still take money without Pro.
    await tester.tap(find.byKey(const ValueKey('goal-add-g1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('goalAddAmount')), '50');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.goals.single.savedCents, 105000);
    // A second goal routes to the paywall instead of creating one.
    await tester.tap(find.byKey(const ValueKey('goal-add-new')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paywall-title')), findsOneWidget);
    expect(store.goals.length, 1);
  });

  testWidgets('forecast is locked without Pro', (tester) async {
    SharedPreferences.setMockInitialValues({
      'onboardingSeen': true,
      'paywallShown': true,
      'welcomePaywallShown': true,
    });
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cash-flow forecast'), 300);
    await tester.tap(find.text('Cash-flow forecast'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('forecast-locked')), findsOneWidget);
    expect(find.byKey(const ValueKey('forecast-verdict')), findsNothing);
  });
}
