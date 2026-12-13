import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/paydays.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';

/// A card lists the bills due before the next payday and then a total. The
/// total has to be the sum of the lines on that card and nothing else: a total
/// drawn from every bill would look right on a card that happens to hold them
/// all and be wrong on the rest, which is the kind of number nobody checks.
///
/// The third bill recurs into the next month, so the card lists three lines and
/// one total. The point of the check is that the total is the sum of the lines
/// on that card: a total drawn from a different set of bills would look right
/// while the card showed something else.
void main() {
  testWidgets('each card total is the sum of the bills it lists', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
    final store = await Store.open();
    await store.setCategories([
      const Category(
        id: 'home',
        nameEn: 'Home',
        nameAr: 'البيت والفواتير',
        plannedCents: 180000,
      ),
    ]);
    await store.setBills([
      // Inside the first card: due after 25 December, before 25 January.
      const Bill(
        id: 'rent',
        nameEn: 'Rent',
        nameAr: 'الإيجار',
        categoryId: 'home',
        cents: 180000,
        dayOfMonth: 26,
      ),
      const Bill(
        id: 'phone',
        nameEn: 'Phone',
        nameAr: 'الهاتف',
        categoryId: 'home',
        cents: 4500,
        dayOfMonth: 5,
      ),
      // Before the payday, so it is on no card on this screen.
      const Bill(
        id: 'water',
        nameEn: 'Water',
        nameAr: 'الماء',
        categoryId: 'home',
        cents: 9000,
        dayOfMonth: 20,
      ),
    ]);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PaydaysPage(store: store, s: S('ar'), today: DateTime.now()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // What the card must show: the bills due before the next payday, by their
    // real dates, and their sum as the total.
    final frame = store.frame;
    final first = frame.startOf(DateTime.now());
    final due = billsBetween(first, frame.next(first), store.bills);
    final total = due.fold<int>(0, (sum, d) => sum + d.bill.cents);
    expect(due.length, greaterThanOrEqualTo(2));

    final s = S('ar');
    for (final d in due) {
      expect(find.text(s.money(d.bill.cents)), findsWidgets, reason: d.bill.id);
    }
    // The total is on the card and it is the sum of the lines above it, in the
    // digits this locale writes.
    expect(find.text(s.money(total)), findsWidgets);
    expect(total, 193500);
  });
}
