import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/period_tab.dart';

/// The one line on the period screen that says how many paydays the period
/// holds, and the view behind it.
///
/// What this cannot see: the drawing. The goldens cover that.
void main() {
  Future<void> pumpPeriod(WidgetTester tester, Store store) async {
    tester.view.physicalSize = const Size(390, 1200);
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

  testWidgets('a four-weekly period holds exactly one payday', (tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    await store.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));
    await pumpPeriod(tester, store);
    // The period now runs payday to payday, 28 days, so it holds the payday it
    // starts on and no other. It used to be a calendar month holding two.
    expect(find.textContaining('راتب واحد في هذه الفترة'), findsOneWidget);
    expect(find.textContaining('راتبان في هذه الفترة'), findsNothing);
    // And the screen does not say the period starts on a day of the month when
    // it starts on a payday.
    expect(find.textContaining('كل 28 يومًا'), findsOneWidget);
    expect(find.textContaining('تبدأ في اليوم'), findsNothing);
  });

  testWidgets('the line opens the next four paydays, the second in the next period', (
    tester,
  ) async {
    // The day is pinned, not read from the clock. This test went red on 25
    // December for one reason only: December had rolled out of the four-payday
    // window. It would have gone green again on some later date with nothing
    // having changed, so it was not testing the line, it was testing the
    // calendar. Pinned to 1 December the next four paydays are 24 December,
    // 21 January, 18 February and 18 March, and the bill on the 5th falls in
    // the period the screen opens on.
    await withClock(Clock.fixed(DateTime(2026, 12, 1, 9)), () async {
      SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
      final store = await Store.open();
      await store.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));
      await store.setBills([
        const Bill(
          id: 'phone',
          nameEn: 'Phone',
          nameAr: 'الهاتف',
          categoryId: 'home',
          cents: 4500,
          dayOfMonth: 5,
        ),
      ]);
      await pumpPeriod(tester, store);
      await tester.tap(find.textContaining('راتب واحد في هذه الفترة'));
      await tester.pumpAndSettle();

      expect(find.text('الرواتب القادمة'), findsOneWidget);
      // Four dates, 28 days apart, and the bills between them by real date.
      expect(find.textContaining('ديسمبر'), findsWidgets);
      expect(find.textContaining('يناير'), findsWidgets);
      expect(find.textContaining('الهاتف'), findsWidgets);
    });
  });
}
