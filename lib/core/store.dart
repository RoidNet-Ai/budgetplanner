import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'debt.dart';
import 'paydays.dart';
import 'period.dart';

/// On-device settings. Nothing leaves the phone.
class Store {
  Store(this._p);
  final SharedPreferences _p;
  static Future<Store> open() async =>
      Store(await SharedPreferences.getInstance());

  String get locale => _p.getString('locale') ?? AppConfig.defaultLocale;

  /// Bumped whenever the interface language changes.
  ///
  /// The app root builds one Directionality for the whole app, above the
  /// Navigator, so pushed pages and dialogs inherit it. That means the root has
  /// to rebuild when the language changes, not just the home screen: without
  /// this the switch from Arabic to English would leave every route laid out in
  /// the direction of the language the app started in.
  final ValueNotifier<int> localeChanges = ValueNotifier<int>(0);

  Future<void> setLocale(String v) async {
    await _p.setString('locale', v);
    localeChanges.value++;
  }

  /// Lesson ids the learner has marked as done.
  Set<String> get done =>
      (_p.getStringList('done') ?? const <String>[]).toSet();
  Future<void> setDone(Set<String> v) => _p.setStringList('done', v.toList());

  /// The day of the month the pay period starts, 1 to 28.
  int get paydayDay => clampPayday(_p.getInt('payday') ?? 1);
  Future<void> setPaydayDay(int v) => _p.setInt('payday', clampPayday(v));

  /// Categories the person plans money into. Seeded on first open with the
  /// everyday ones, because an empty planner teaches nothing.
  List<Category> get categories {
    final raw = _p.getString('categories');
    if (raw == null) return seedCategories;
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Category.fromJson(e as Map<String, Object?>))
        .toList();
  }

  Future<void> setCategories(List<Category> v) =>
      _p.setString('categories', jsonEncode([for (final c in v) c.toJson()]));

  /// The plan each category made for each period.
  ///
  /// On first read, the single number each category used to carry is migrated:
  /// it becomes the plan for the period the person is in, and every period from
  /// the first recorded spending to that one gets its own entry with the same
  /// number. Nothing a person has already seen moves, which is the only
  /// acceptable outcome for a migration of money.
  PlanBook get plans {
    final raw = _p.getString('plans');
    if (raw != null) {
      return PlanBook.fromJson(jsonDecode(raw) as Map<String, Object?>);
    }
    final migrated = _migratedPlans();
    _p.setString('plans', jsonEncode(migrated.toJson()));
    return migrated;
  }

  PlanBook _migratedPlans() {
    final book = <String, int>{};
    final now = DateTime.now();
    final f = frame;
    final current = f.startOf(now);
    final starts = <DateTime>[];
    final entries = this.entries;
    if (entries.isNotEmpty) {
      var earliest = entries.first.date;
      for (final e in entries) {
        if (e.date.isBefore(earliest)) earliest = e.date;
      }
      var cursor = f.startOf(earliest);
      var guard = 0;
      while (!cursor.isAfter(current) && guard < 600) {
        starts.add(cursor);
        cursor = f.next(cursor);
        guard++;
      }
    }
    if (!starts.contains(current)) starts.add(current);
    for (final c in categories) {
      for (final start in starts) {
        book[PlanBook.keyFor(c.id, start)] = c.plannedCents;
      }
    }
    return PlanBook(book);
  }

  /// Set one category's plan for one period. Later periods inherit it until
  /// they are given a plan of their own; earlier periods are untouched.
  Future<void> setPlan(
    String categoryId,
    DateTime periodStart, {
    required int cents,
  }) async {
    final next = plans.withPlan(categoryId, periodStart, cents);
    await _p.setString('plans', jsonEncode(next.toJson()));
  }

  List<Entry> get entries {
    final raw = _p.getString('entries');
    if (raw == null) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Entry.fromJson(e as Map<String, Object?>)).toList();
  }

  Future<void> setEntries(List<Entry> v) =>
      _p.setString('entries', jsonEncode([for (final e in v) e.toJson()]));

  /// Bills that come back every month. Empty until the person adds one: a
  /// guessed rent would be a number about their life that they never gave.
  List<Bill> get bills {
    final raw = _p.getString('bills');
    if (raw == null) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Bill.fromJson(e as Map<String, Object?>)).toList();
  }

  Future<void> setBills(List<Bill> v) =>
      _p.setString('bills', jsonEncode([for (final b in v) b.toJson()]));

  /// How the person is paid. Defaults to the period's own payday day, so an
  /// app that has never been told still answers sensibly.
  PaySchedule get paySchedule {
    final raw = _p.getString('paySchedule');
    if (raw == null) return PaySchedule.monthly(paydayDay);
    return PaySchedule.fromJson(jsonDecode(raw) as Map<String, Object?>);
  }

  /// Where periods begin and end for the schedule the person set.
  ///
  /// If the person changed how they are paid, every era is kept: a date is read
  /// by the frame that was in force when it happened, so switching, switching
  /// back and switching again does not re-date a period recorded under an
  /// earlier schedule.
  PeriodFrame get frame {
    final eras = _eras;
    if (eras.length == 1) return frameFor(eras.first.schedule);
    return frameForHistory(
      [for (final e in eras) e.schedule],
      [for (final e in eras) e.since],
    );
  }

  /// Every schedule this store has used, oldest first, with the date it was
  /// chosen. The first has no date: it is what the store started with.
  List<({PaySchedule schedule, DateTime? since})> get _eras {
    final raw = _p.getString('payScheduleEras');
    if (raw != null) {
      final list = jsonDecode(raw) as List<dynamic>;
      final eras = <({PaySchedule schedule, DateTime? since})>[];
      for (final e in list) {
        final map = e as Map<String, Object?>;
        eras.add((
          schedule: PaySchedule.fromJson(
            map['schedule'] as Map<String, Object?>,
          ),
          since: DateTime.tryParse((map['since'] as String?) ?? ''),
        ));
      }
      if (eras.isNotEmpty) return eras;
    }
    // A store written by the first version of this feature kept one previous
    // schedule and one date; read it as the two eras it describes.
    final rawPrevious = _p.getString('paySchedulePrevious');
    final date = DateTime.tryParse(_p.getString('payScheduleChangedOn') ?? '');
    if (rawPrevious != null && date != null) {
      return [
        (
          schedule: PaySchedule.fromJson(
            jsonDecode(rawPrevious) as Map<String, Object?>,
          ),
          since: null,
        ),
        (schedule: paySchedule, since: date),
      ];
    }
    return [(schedule: paySchedule, since: null)];
  }

  Future<void> _saveEras(
    List<({PaySchedule schedule, DateTime? since})> eras,
  ) => _p.setString(
    'payScheduleEras',
    jsonEncode([
      for (final e in eras)
        {
          'schedule': e.schedule.toJson(),
          'since': e.since?.toIso8601String(),
        },
    ]),
  );

  /// The date the person changed how they are paid, or null if never.
  DateTime? get payScheduleChangedOn {
    final eras = _eras;
    return eras.length < 2 ? null : eras.last.since;
  }

  /// Store the schedule. A change of cycle opens a new era and keeps every one
  /// before it, so the periods already lived through keep their dates. A change
  /// that keeps the cycle (another day of the month) rewrites the current era,
  /// because the frame is the same shape.
  Future<void> setPaySchedule(PaySchedule v) async {
    final eras = _eras;
    final current = eras.last.schedule;
    if (current.cycle != v.cycle) {
      await _saveEras([...eras, (schedule: v, since: DateTime.now())]);
    } else {
      await _saveEras([
        ...eras.take(eras.length - 1),
        (schedule: v, since: eras.last.since),
      ]);
    }
    await _p.setString('paySchedule', jsonEncode(v.toJson()));
  }

  /// The debts the person is paying off. Empty until they add one: a guessed
  /// balance would be a number about their life that they never gave.
  List<Debt> get debts {
    final raw = _p.getString('debts');
    if (raw == null) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return [
      for (final e in list) Debt.fromJson(e as Map<String, Object?>),
    ];
  }

  Future<void> setDebts(List<Debt> v) =>
      _p.setString('debts', jsonEncode([for (final d in v) d.toJson()]));

  /// Paydays the person marked as a bonus, by date. A label, not money: nothing
  /// is added to or taken from any category by marking one.
  Set<String> get bonusPaydays =>
      (_p.getStringList('bonusPaydays') ?? const <String>[]).toSet();

  /// The category a bonus payday was put towards, by date, for the person's own
  /// reference. The label alone moves no money.
  Map<String, String> get bonusTargets {
    final raw = _p.getString('bonusTargets');
    if (raw == null) return const {};
    return (jsonDecode(raw) as Map).map(
      (k, v) => MapEntry(k as String, v as String),
    );
  }

  /// The amount the person plans to put from a bonus towards its category, in
  /// cents, by date. Their own number: never pre-filled from pay history or
  /// from an earlier bonus, and absent when they left the field empty.
  Map<String, int> get bonusAmounts {
    final raw = _p.getString('bonusAmounts');
    if (raw == null) return const {};
    return (jsonDecode(raw) as Map).map(
      (k, v) => MapEntry(k as String, (v as num).toInt()),
    );
  }

  Future<void> setBonusPayday(
    DateTime payday, {
    required String categoryId,
    required bool bonus,
  }) async {
    final key = _dateKey(payday);
    final days = bonusPaydays;
    final targets = Map<String, String>.from(bonusTargets);
    if (bonus) {
      days.add(key);
      targets[key] = categoryId;
    } else {
      days.remove(key);
      targets.remove(key);
      // Removing the mark removes the plan with it, so no number outlives the
      // label that explains it.
      final amounts = Map<String, int>.from(bonusAmounts);
      amounts.remove(key);
      await _p.setString('bonusAmounts', jsonEncode(amounts));
    }
    await _p.setStringList('bonusPaydays', days.toList());
    await _p.setString('bonusTargets', jsonEncode(targets));
  }

  /// Sets or clears the plan amount on a payday already marked as a bonus. A
  /// null amount keeps the label and drops only the number.
  Future<void> setBonusAmount(DateTime payday, int? cents) async {
    final amounts = Map<String, int>.from(bonusAmounts);
    if (cents == null || cents <= 0) {
      amounts.remove(_dateKey(payday));
    } else {
      amounts[_dateKey(payday)] = cents;
    }
    await _p.setString('bonusAmounts', jsonEncode(amounts));
  }

  static String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String bonusKey(DateTime d) => _dateKey(d);

  /// Bills marked paid, keyed by the period they were paid in, so the same bill
  /// comes back unpaid in the next period.
  Set<String> get paidBills =>
      (_p.getStringList('paidBills') ?? const <String>[]).toSet();

  static String paidKey(DateTime periodStart, String billId) =>
      '${periodStart.year}-${periodStart.month}-$billId';

  Future<void> setBillPaid(DateTime periodStart, String billId, bool paid) {
    final next = paidBills;
    final key = paidKey(periodStart, billId);
    if (paid) {
      next.add(key);
    } else {
      next.remove(key);
    }
    return _p.setStringList('paidBills', next.toList());
  }
}

/// The categories a new planner starts with: the ones almost every household
/// has, with a plan of zero so the first thing the person does is decide the
/// numbers rather than accept ours.
const seedCategories = <Category>[
  Category(
    id: 'home',
    nameEn: 'Home and bills',
    nameAr: 'البيت والفواتير',
    plannedCents: 0,
  ),
  Category(
    id: 'food',
    nameEn: 'Food and groceries',
    nameAr: 'الطعام والتسوق',
    plannedCents: 0,
  ),
  Category(
    id: 'transport',
    nameEn: 'Transport',
    nameAr: 'المواصلات',
    plannedCents: 0,
  ),
  Category(id: 'health', nameEn: 'Health', nameAr: 'الصحة', plannedCents: 0),
  Category(
    id: 'school',
    nameEn: 'School and children',
    nameAr: 'المدرسة والأطفال',
    plannedCents: 0,
  ),
  Category(
    id: 'debt',
    nameEn: 'Debt and instalments',
    nameAr: 'الديون والأقساط',
    plannedCents: 0,
  ),
  Category(id: 'saving', nameEn: 'Saving', nameAr: 'الادخار', plannedCents: 0),
  Category(id: 'other', nameEn: 'Other', nameAr: 'أخرى', plannedCents: 0),
];
