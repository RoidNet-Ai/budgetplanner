import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/period_tab.dart';

/// Opening an older period from the history list.
///
/// The list is the only place that shows which periods exist, so a row that
/// cannot be opened is a dead control. What this cannot see: the drawing of the
/// card. The golden frame covers that.
void main() {
  testWidgets('tapping a period in the history opens that period', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    final now = DateTime.now();
    final older = periodStart(DateTime(now.year, now.month - 2, 26), 25);
    await store.setCategories([
      const Category(
        id: 'food',
        nameEn: 'Food',
        nameAr: 'الطعام',
        plannedCents: 90000,
      ),
    ]);
    await store.setEntries([
      Entry(
        id: 'old',
        categoryId: 'food',
        cents: 42000,
        date: DateTime(older.year, older.month, 26),
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: PeriodTab(store: store, s: S('ar'))),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll the history card into view and open the older period.
    await tester.dragUntilVisible(
      find.byKey(ValueKey('history-${older.toIso8601String()}')),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('history-${older.toIso8601String()}')));
    await tester.pumpAndSettle();

    // The screen moved: the summary now reports the older period's spending,
    // which the period on screen before the tap did not have.
    expect(find.text('المصروف 420.00 من 900.00'), findsOneWidget);
    expect(find.text('المصروف 0.00 من 900.00'), findsNothing);
    // The list needs two periods to say anything, and the one just opened is
    // the oldest with spending in it, so the card steps aside rather than
    // showing a single row comparing the period with itself.
    expect(
      find.byKey(ValueKey('history-${older.toIso8601String()}')),
      findsNothing,
    );
  });
}
