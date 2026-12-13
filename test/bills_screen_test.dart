import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/period_tab.dart';

/// The bills card as a person meets it: the add dialog, the paid tick, and the
/// still-to-pay total moving with the tick.
///
/// What this cannot see: the drawing. The golden frame covers that.
void main() {
  Future<Store> openStore() async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    return Store.open();
  }

  Future<void> pumpPeriod(WidgetTester tester, Store store) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: PeriodTab(store: store, s: S('ar'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a bill can be added from the card and comes back after reload', (
    tester,
  ) async {
    final store = await openStore();
    await pumpPeriod(tester, store);
    expect(find.text('لا فواتير بعد. أضف الإيجار أو فاتورة خدمة وستعود كل فترة.'),
        findsOneWidget);

    await tester.tap(find.text('أضف فاتورة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('billName')), 'الإنترنت');
    await tester.enterText(find.byKey(const ValueKey('billAmount')), '٢٥٠٫٠٠');
    await tester.enterText(find.byKey(const ValueKey('billDay')), '٢٠');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('الإنترنت'), findsOneWidget);
    final saved = (await Store.open()).bills.single;
    expect(saved.cents, 25000);
    expect(saved.dayOfMonth, 20);
  });

  testWidgets('a bill can be corrected without losing its paid mark', (
    tester,
  ) async {
    final store = await openStore();
    final start = periodStart(DateTime.now(), 25);
    await store.setBills([
      Bill(
        id: 'net',
        nameEn: 'Internet',
        nameAr: 'الإنترنت',
        categoryId: 'home',
        cents: 25000,
        dayOfMonth: start.day,
      ),
    ]);
    await store.setBillPaid(start, 'net', true);
    await pumpPeriod(tester, store);

    // Open the bill itself and change its amount.
    await tester.tap(find.text('الإنترنت'));
    await tester.pumpAndSettle();
    expect(find.text('عدّل هذه الفاتورة'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('billAmount')), '٣٠٠٫٠٠');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    final reloaded = await Store.open();
    expect(reloaded.bills.single.cents, 30000);
    expect(reloaded.bills.single.id, 'net');
    // The paid mark belongs to the bill, not to the amount, so it survives.
    expect(reloaded.paidBills, contains(Store.paidKey(start, 'net')));
  });

  testWidgets('the tick marks the bill paid and moves the total to zero', (
    tester,
  ) async {
    final store = await openStore();
    final start = periodStart(DateTime.now(), 25);
    await store.setBills([
      Bill(
        id: 'net',
        nameEn: 'Internet',
        nameAr: 'الإنترنت',
        categoryId: 'home',
        cents: 25000,
        // A day inside the period on screen, whichever month it is today.
        dayOfMonth: start.day,
      ),
    ]);
    await pumpPeriod(tester, store);
    expect(find.text('٢٥٠٫٠٠'), findsWidgets);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();

    final reloaded = await Store.open();
    // The stored key is year-month-id, not a Store call: lib/core/store.dart:68 builds it as
    //   '${periodStart.year}-${periodStart.month}-$billId'
    // with the month unpadded. Written out here so a change to that format has to change this test.
    expect(reloaded.paidBills, contains('${start.year}-${start.month}-net'),
        reason: 'the paid marker key must be year-month-id');
    expect(find.text('٠٫٠٠'), findsWidgets);
  });
}
