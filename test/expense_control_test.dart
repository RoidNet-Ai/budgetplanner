import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/features/expenses_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Full control of the person's own data, free: edit and delete
/// expenses, search/filter/sort, edit income, reset a period and reset
/// everything. Nothing here is behind Pro.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Entry entry(String id, String cat, int cents, int day) => Entry(
    id: id,
    categoryId: cat,
    cents: cents,
    date: DateTime(2026, 12, day),
  );

  test('search, filter and sort expenses', () {
    final cats = [
      const Category(id: 'food', nameEn: 'Food', nameAr: 'طعام', plannedCents: 0),
      const Category(
        id: 'bus',
        nameEn: 'Transport',
        nameAr: 'مواصلات',
        plannedCents: 0,
      ),
    ];
    final entries = [
      entry('a', 'food', 500, 1),
      entry('b', 'bus', 200, 3),
      entry('c', 'food', 900, 2),
    ];
    List<String> ids(List<Entry> list) => [for (final e in list) e.id];

    expect(
      ids(filterExpenses(entries, categories: cats, locale: 'en')),
      ['b', 'c', 'a'],
      reason: 'newest first',
    );
    expect(
      ids(
        filterExpenses(
          entries,
          categories: cats,
          locale: 'en',
          sort: ExpenseSort.oldest,
        ),
      ),
      ['a', 'c', 'b'],
    );
    expect(
      ids(
        filterExpenses(
          entries,
          categories: cats,
          locale: 'en',
          sort: ExpenseSort.biggest,
        ),
      ),
      ['c', 'a', 'b'],
    );
    expect(
      ids(
        filterExpenses(
          entries,
          categories: cats,
          locale: 'en',
          sort: ExpenseSort.smallest,
        ),
      ),
      ['b', 'a', 'c'],
    );
    expect(
      ids(
        filterExpenses(
          entries,
          categories: cats,
          locale: 'en',
          categoryId: 'food',
        ),
      ),
      ['c', 'a'],
      reason: 'category filter',
    );
    expect(
      ids(
        filterExpenses(entries, categories: cats, locale: 'en', query: 'food'),
      ),
      ['c', 'a'],
      reason: 'search by group name',
    );
    expect(
      ids(
        filterExpenses(entries, categories: cats, locale: 'ar', query: 'طعام'),
      ),
      ['c', 'a'],
      reason: 'Arabic search',
    );
  });

  test('edit and delete an expense, edit income', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await store.setEntries([entry('a', 'food', 500, 1), entry('b', 'bus', 200, 2)]);

    // Edit amount and category.
    await store.setEntries([
      for (final e in store.entries)
        e.id == 'a' ? e.copyWith(cents: 750, categoryId: 'bus') : e,
    ]);
    expect(store.entries.first.cents, 750);
    expect(store.entries.first.categoryId, 'bus');

    // Delete.
    await store.setEntries([
      for (final e in store.entries)
        if (e.id != 'a') e,
    ]);
    expect(store.entries.length, 1);
    expect(store.entries.single.id, 'b');

    // Income is editable and free.
    await store.setExpectedIncomeCents(250000);
    expect(store.expectedIncomeCents, 250000);
    await store.setExpectedIncomeCents(0);
    expect(store.expectedIncomeCents, 0);
  });

  test('reset period clears only that period', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await store.setEntries([
      entry('old', 'food', 100, 1),
      entry('now', 'food', 200, 15),
      entry('later', 'food', 300, 28),
    ]);
    await store.setDone({'l1'});
    final removed = await store.resetPeriod(
      DateTime(2026, 12, 10),
      DateTime(2026, 12, 20),
    );
    expect(removed, 1);
    expect([for (final e in store.entries) e.id], ['old', 'later']);
    expect(store.done, contains('l1'), reason: 'lessons stay');
  });

  test('reset all clears budget data, keeps language and Pro cache', () async {
    SharedPreferences.setMockInitialValues({
      'locale': 'ar',
      'currency': 'SAR',
      'is_premium': true,
    });
    final store = await Store.open();
    await store.setEntries([entry('a', 'food', 500, 1)]);
    await store.setDone({'l1', 'l2'});
    await store.setLessonStep(3, 4);
    await store.setExpectedIncomeCents(100000);

    // A backup taken before reset carries the data.
    final backup = store.exportBackup();
    expect((backup['data'] as Map).containsKey('entries'), isTrue);

    await store.resetAllData();
    expect(store.entries, isEmpty);
    expect(store.done, isEmpty);
    expect(store.lessonStep(3), 0);
    expect(store.expectedIncomeCents, 0);
    expect(store.locale, 'ar', reason: 'language stays');
    expect(store.currency, 'SAR', reason: 'currency stays');
    expect(store.cachedPro, isTrue, reason: 'paid Pro is not taken away');

    // The backup restores what reset cleared.
    expect(await store.importBackup(backup), isTrue);
    expect(store.entries.length, 1);
    expect(store.done, containsAll(['l1', 'l2']));
  });

  test('lesson progress is saved and resumed', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    expect(store.lessonStep(1), 0);
    await store.setLessonStep(1, 5);
    expect(store.lessonStep(1), 5);
    await store.setLessonStep(1, 0);
    expect(store.lessonStep(1), 0);
  });
}
