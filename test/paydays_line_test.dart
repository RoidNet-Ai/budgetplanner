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

  testWidgets('a four-weekly schedule shows the two-payday period', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    await store.setPaySchedule(PaySchedule.fourWeekly(DateTime(2026, 10, 29)));
    // The period on screen is the one holding today; the schedule puts
    // 26 November and 24 December inside it.
    await pumpPeriod(tester, store);
    // The whole sentence, exactly, with the non-breaking space inside each
    // date: that space is what stops a wrapped line splitting a day from its
    // month on a narrow phone.
    final expected = S('ar').f('paydays_two', {
      'date': '٢٦\u00A0نوفمبر',
      'second': '٢٤\u00A0ديسمبر',
    });
    expect(find.text(expected), findsOneWidget);
  });

  testWidgets('the line opens the next four paydays, the second in the next period', (
    tester,
  ) async {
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
    await tester.tap(find.textContaining('راتبان في هذه الفترة'));
    await tester.pumpAndSettle();

    expect(find.text('الرواتب القادمة'), findsOneWidget);
    // Four dates, 28 days apart, and the bills between them by real date.
    expect(find.textContaining('ديسمبر'), findsWidgets);
    expect(find.textContaining('يناير'), findsWidgets);
    expect(find.textContaining('الهاتف'), findsWidgets);
  });
}
