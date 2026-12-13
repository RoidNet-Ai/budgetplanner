import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/budget_math.dart';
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

    final money = RegExp(r'^[٠-٩0-9][٠-٩0-9٫.,]*$');
    final card = find.byType(Card).first;
    final texts = tester
        .widgetList<Text>(
          find.descendant(of: card, matching: find.byType(Text)),
        )
        .map((t) => t.data ?? '')
        .toList();
    final figures = texts.where((t) => money.hasMatch(t.trim())).toList();
    expect(
      figures.length,
      greaterThanOrEqualTo(3),
      reason: 'bills and a total, found $figures',
    );
    final cents = figures.map(parseMoney).toList();
    final total = cents.last;
    final lines = cents.take(cents.length - 1);
    expect(total, lines.fold<int>(0, (sum, c) => sum + c), reason: '$figures');
    // The figures are 1,800.00, 45.00 and 1,935.00 in Arabic-Indic digits: a
    // frame that reads 18,000 is reading the tiny decimal separator, not a
    // different sum.
    expect(cents.take(2).toList(), [180000, 4500]);
    expect(total, 193500);
  });
}
