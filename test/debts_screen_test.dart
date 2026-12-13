import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/debt.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/debts_page.dart';

/// The screen shows the worked example's own numbers: 1,200.00 at 12% a year
/// paying 110.00 a month clears in twelve months and costs 77.11.
void main() {
  Future<Store> open(WidgetTester tester, {String locale = 'en'}) async {
    SharedPreferences.setMockInitialValues({'locale': locale, 'payday': 25});
    final store = await Store.open();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: DebtsPage(store: store, s: S(locale)),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('a debt added on the screen shows the numbers the model gives', (
    tester,
  ) async {
    final store = await open(tester);
    expect(find.text(S('en').t('no_debts')), findsOneWidget);

    await tester.tap(find.text(S('en').t('add_debt')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('debtName')), 'Car');
    await tester.enterText(find.byKey(const ValueKey('debtPrincipal')), '1200');
    await tester.enterText(find.byKey(const ValueKey('debtRate')), '12');
    await tester.enterText(find.byKey(const ValueKey('debtPayment')), '110');
    await tester.tap(find.text(S('en').t('save')));
    await tester.pumpAndSettle();

    final debt = store.debts.single;
    expect(debt.principalCents, 120000);
    expect(debt.annualBps, 1200);
    expect(debt.paymentCents, 11000);
    expect(payoff(debt).months, 12);
    expect(payoff(debt).interestCents, 7711);
    // The screen says what the model says, in the money this locale writes.
    expect(
      find.text(S('en').f('debt_payoff', {
        'months': '12 months',
        'interest': '77.11',
      })),
      findsOneWidget,
    );
  });

  testWidgets('a payment that cannot clear the debt says so', (tester) async {
    await open(tester);
    await tester.tap(find.text(S('en').t('add_debt')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('debtName')), 'Card');
    await tester.enterText(
      find.byKey(const ValueKey('debtPrincipal')),
      '10000',
    );
    await tester.enterText(find.byKey(const ValueKey('debtRate')), '12');
    await tester.enterText(find.byKey(const ValueKey('debtPayment')), '100');
    await tester.tap(find.text(S('en').t('save')));
    await tester.pumpAndSettle();
    // 10,000.00 at 12% is 100.00 of interest in the first month, so paying
    // 100.00 never touches the balance.
    expect(find.textContaining('never falls'), findsOneWidget);
    expect(find.textContaining('Clears in'), findsNothing);
  });

  testWidgets('the Arabic screen states the convention and counts in words', (
    tester,
  ) async {
    // The debt is in the store before the page is built: re-pumping the same
    // widget type reuses its State, and its list was read once on creation.
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    await store.setDebts(const [
      Debt(
        id: 'd1',
        name: 'سيارة',
        principalCents: 120000,
        annualBps: 1200,
        paymentCents: 11000,
      ),
    ]);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: DebtsPage(store: store, s: S('ar'))),
    );
    await tester.pumpAndSettle();
    final s = S('ar');
    expect(find.text(s.t('debts_intro')), findsOneWidget);
    // Twelve months is the many form in Arabic: {count} شهرًا.
    expect(
      find.text(s.f('debt_payoff', {
        'months': s.arabicCount(
          12,
          one: s.t('debt_month_one'),
          two: s.t('debt_month_two'),
          few: s.t('debt_month_few'),
          many: s.t('debt_month_many'),
        ),
        'interest': s.money(7711),
      })),
      findsOneWidget,
    );
  });
}
