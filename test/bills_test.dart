import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';

/// Recurring bills inside a pay period.
///
/// The one thing that can go quietly wrong is placement: a period runs from one
/// payday to the next, so a bill due on the 5th and a bill due on the 26th sit
/// on opposite sides of a period that starts on the 25th. Put both in the first
/// month and every household's totals are wrong by half its bills, with nothing
/// on the screen to show it.
///
/// What this cannot see: whether the person remembered to add the bill, and how
/// the list is drawn. The screen check is the frame.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Bill bill(int day, {String id = 'b', int cents = 10000}) => Bill(
    id: id,
    nameEn: 'Bill',
    nameAr: 'فاتورة',
    categoryId: 'home',
    cents: cents,
    dayOfMonth: day,
  );

  group('placement', () {
    test('a bill after the payday day lands in the first month', () {
      final start = DateTime(2027, 3, 25);
      expect(billDueIn(bill(26), start), DateTime(2027, 3, 26));
      expect(billDueIn(bill(31), start), DateTime(2027, 3, 31));
    });

    test('a bill before the payday day lands in the second month', () {
      final start = DateTime(2027, 3, 25);
      expect(billDueIn(bill(5), start), DateTime(2027, 4, 5));
      expect(billDueIn(bill(1), start), DateTime(2027, 4, 1));
    });

    test('a bill on the payday day belongs to the period that starts', () {
      final start = DateTime(2027, 3, 25);
      expect(billDueIn(bill(25), start), DateTime(2027, 3, 25));
    });

    test('a day the month does not have uses that month last day', () {
      // 31 April does not exist, and the answer must not become 1 May, which
      // would move the bill out of the period it was placed in.
      final start = DateTime(2027, 3, 25);
      expect(billDueIn(bill(31), start), DateTime(2027, 3, 31));
      final april = DateTime(2027, 4, 25);
      expect(billDueIn(bill(31), april), DateTime(2027, 4, 30));
      final february = DateTime(2027, 2, 1);
      expect(billDueIn(bill(31), february), DateTime(2027, 2, 28));
    });

    test('a payday on the first keeps a calendar month', () {
      final start = DateTime(2027, 3, 1);
      expect(billDueIn(bill(15), start), DateTime(2027, 3, 15));
      expect(billDueIn(bill(31), start), DateTime(2027, 3, 31));
    });
  });

  group('the list for one period', () {
    test('is ordered by the date it falls due', () {
      final start = DateTime(2027, 3, 25);
      final due = billsDueIn(start, 25, [
        bill(5, id: 'april'),
        bill(26, id: 'march'),
        bill(1, id: 'first'),
      ]);
      expect(due.map((d) => d.bill.id).toList(), ['march', 'first', 'april']);
      expect(due.first.due, DateTime(2027, 3, 26));
      expect(due.last.due, DateTime(2027, 4, 5));
    });

    test('holds every bill exactly once across two periods', () {
      final march = billsDueIn(DateTime(2027, 3, 25), 25, [bill(5)]);
      final april = billsDueIn(DateTime(2027, 4, 25), 25, [bill(5)]);
      expect(march.single.due, DateTime(2027, 4, 5));
      expect(april.single.due, DateTime(2027, 5, 5));
    });

    test('no bills means an empty list, not a crash', () {
      expect(billsDueIn(DateTime(2027, 3, 25), 25, const []), isEmpty);
    });
  });

  group('paid marks', () {
    test('a paid bill is paid for its own period only', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await Store.open();
      final start = DateTime(2027, 3, 25);
      await store.setBillPaid(start, 'rent', true);
      expect(store.paidBills, contains(Store.paidKey(start, 'rent')));
      expect(
        store.paidBills,
        isNot(contains(Store.paidKey(periodEnd(start, 25), 'rent'))),
      );
      await store.setBillPaid(start, 'rent', false);
      expect(store.paidBills, isEmpty);
    });

    test('bills survive a reload with their day and amount', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await Store.open();
      await store.setBills([
        const Bill(
          id: 'rent',
          nameEn: 'Rent',
          nameAr: 'الإيجار',
          categoryId: 'home',
          cents: 250000,
          dayOfMonth: 26,
        ),
      ]);
      final reloaded = await Store.open();
      final back = reloaded.bills.single;
      expect(back.id, 'rent');
      expect(back.cents, 250000);
      expect(back.dayOfMonth, 26);
      expect(back.nameAr, 'الإيجار');
    });
  });
}
