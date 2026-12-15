import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/daily_budget.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';

/// Backup and restore are free and complete: export one JSON file, wipe
/// the phone, restore, and every total matches. This is the answer to
/// the competitors' most-hated failure (data lost to a sync error or
/// locked behind Premium export), so it is proven by totals, not by
/// the file merely existing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('export then restore on a clean store matches every total', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await store.setLocale('ar');
    await store.setCurrency('SAR');
    await store.setPaydayDay(25);
    await store.setEntries([
      Entry(
        id: 'e1',
        categoryId: 'food',
        cents: 1250,
        date: DateTime(2026, 12, 1),
      ),
      Entry(
        id: 'e2',
        categoryId: 'home',
        cents: 180000,
        date: DateTime(2026, 12, 2),
      ),
      Entry(
        id: 'e3',
        categoryId: 'food',
        cents: 4999,
        date: DateTime(2026, 12, 3),
      ),
    ]);
    await store.setGoals([
      const SavingsGoal(
        id: 'g1',
        name: 'Trip',
        targetCents: 50000,
        savedCents: 12500,
      ),
    ]);
    await store.setBills([
      const Bill(
        id: 'rent',
        nameEn: 'Rent',
        nameAr: 'الإيجار',
        categoryId: 'home',
        cents: 180000,
        dayOfMonth: 26,
      ),
    ]);
    final spentBefore = store.entries.fold<int>(0, (a, e) => a + e.cents);
    final goalSavedBefore = store.goals.fold<int>(
      0,
      (a, g) => a + g.savedCents,
    );

    // The file the person keeps: JSON text, round-tripped as text.
    final fileText = jsonEncode(store.exportBackup());
    expect(fileText.contains('is_premium'), isFalse,
        reason: 'a backup file must never carry the Pro entitlement');

    // A clean phone.
    SharedPreferences.setMockInitialValues({});
    final restored = await Store.open();
    expect(restored.entries, isEmpty);
    final decoded = Map<String, Object?>.from(
      jsonDecode(fileText) as Map,
    );
    expect(await restored.importBackup(decoded), isTrue);

    expect(restored.entries.length, 3);
    expect(
      restored.entries.fold<int>(0, (a, e) => a + e.cents),
      spentBefore,
    );
    expect(restored.goals.length, 1);
    expect(
      restored.goals.fold<int>(0, (a, g) => a + g.savedCents),
      goalSavedBefore,
    );
    expect(restored.bills.single.cents, 180000);
    expect(restored.locale, 'ar');
    expect(restored.currency, 'SAR');
    expect(restored.paydayDay, 25);
  });

  test('a foreign or corrupt file changes nothing', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    await store.setEntries([
      Entry(
        id: 'e1',
        categoryId: 'food',
        cents: 700,
        date: DateTime(2026, 12, 1),
      ),
    ]);
    expect(
      await store.importBackup({'app': 'other', 'backupVersion': 1, 'data': {}}),
      isFalse,
    );
    expect(
      await store.importBackup({
        'app': 'budgetplanner',
        'backupVersion': 1,
        'data': {'entries': 42},
      }),
      isFalse,
    );
    expect(
      await store.importBackup({
        'app': 'budgetplanner',
        'backupVersion': 1,
        'data': {'is_premium': true},
      }),
      isFalse,
      reason: 'a backup must never grant Pro',
    );
    expect(store.entries.single.cents, 700);
  });
}
