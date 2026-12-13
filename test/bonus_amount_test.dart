import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';

/// The bonus plan amount: the person's own number, empty until they type one.
///
/// What this cannot see: the drawing. The goldens cover that, and they carry no
/// amount because the field starts empty.
void main() {
  Future<void> pumpView(WidgetTester tester, Store store) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PaydaysPage(
            store: store,
            s: S('ar'),
            today: DateTime(2026, 12, 13),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<Store> fourWeeklyStore() async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    await store.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));
    return store;
  }

  test('an amount is stored with its label and cleared on its own', () async {
    final store = await fourWeeklyStore();
    final day = DateTime(2026, 12, 24);
    await store.setBonusPayday(day, categoryId: 'home', bonus: true);
    expect(store.bonusAmounts, isEmpty);

    await store.setBonusAmount(day, 25000);
    expect(store.bonusAmounts[Store.bonusKey(day)], 25000);
    // The label is untouched by writing a number.
    expect(store.bonusPaydays, contains(Store.bonusKey(day)));

    await store.setBonusAmount(day, null);
    expect(store.bonusAmounts, isEmpty);
    expect(store.bonusPaydays, contains(Store.bonusKey(day)));

    // Removing the mark removes the number with it.
    await store.setBonusAmount(day, 25000);
    await store.setBonusPayday(day, categoryId: '', bonus: false);
    expect(store.bonusPaydays, isNot(contains(Store.bonusKey(day))));
    expect(store.bonusAmounts, isEmpty);
  });

  testWidgets('the field opens empty, saves what was typed, and clears', (
    tester,
  ) async {
    final store = await fourWeeklyStore();
    await pumpView(tester, store);

    // Mark 24 December as a bonus towards the first category.
    await tester.tap(find.byKey(const ValueKey('bonus-2026-12-24')));
    await tester.pumpAndSettle();
    final category = store.categories.first.name('ar');
    await tester.tap(find.text(category).last);
    await tester.pumpAndSettle();

    // The amount field is there, and empty: nothing pre-filled from history.
    final field = find.byKey(const ValueKey('bonusAmount'));
    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);

    // Arabic-Indic digits are what an Arabic keyboard types.
    await tester.enterText(field, '٢٥٠');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('خطتك: ٢٥٠٫٠٠'), findsOneWidget);
    expect(store.bonusAmounts[Store.bonusKey(DateTime(2026, 12, 24))], 25000);

    // Clearing the field keeps the label and drops only the number.
    await tester.tap(find.byKey(const ValueKey('bonus-2026-12-24')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عدّل مبلغ خطتك'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field).controller!.text,
      '٢٥٠٫٠٠',
      reason: 'the person edits their own number, not an app figure',
    );
    await tester.enterText(field, '');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.textContaining('خطتك:'), findsNothing);
    expect(find.textContaining('مكافأة'), findsWidgets);
    expect(store.bonusAmounts, isEmpty);
  });
}
