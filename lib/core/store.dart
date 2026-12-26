import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import 'config/app_config.dart';
import 'daily_budget.dart';
import 'debt.dart';
import 'paydays.dart';
import 'period.dart';
import 'package:clock/clock.dart';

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

  /// Where the person stopped inside a lesson (page 0..8), so leaving a
  /// lesson and coming back lands on the same page.
  int lessonStep(int number) {
    final map = _decodeMap('lessonSteps');
    final v = map?['l$number'];
    return v is int ? v : 0;
  }

  Future<void> setLessonStep(int number, int page) async {
    final map = Map<String, Object?>.from(_decodeMap('lessonSteps') ?? {});
    if (page <= 0) {
      map.remove('l$number');
    } else {
      map['l$number'] = page;
    }
    await _p.setString('lessonSteps', jsonEncode(map));
  }

  /// Lessons opened one at a time by a rewarded ad. Persisted, so a reward
  /// the person earned is not taken back on the next launch.
  Set<String> get rewardedLessons =>
      (_p.getStringList('rewardedLessons') ?? const <String>[]).toSet();
  Future<void> unlockRewardedLesson(String id) =>
      _p.setStringList('rewardedLessons', {...rewardedLessons, id}.toList());

  /// First-run flow state. The paywall is offered once, after onboarding,
  /// and never again on its own; these flags are what keep that promise.
  bool get onboardingSeen => _p.getBool('onboardingSeen') ?? false;
  Future<void> setOnboardingSeen() => _p.setBool('onboardingSeen', true);
  bool get paywallShown => _p.getBool('paywallShown') ?? false;
  Future<void> setPaywallShown() => _p.setBool('paywallShown', true);

  /// The welcome (discount) paywall shown once right after the first
  /// paywall is closed. Its own flag, so the pair can never repeat.
  bool get welcomePaywallShown => _p.getBool('welcomePaywallShown') ?? false;
  Future<void> setWelcomePaywallShown() =>
      _p.setBool('welcomePaywallShown', true);

  /// Currency label the person picked in onboarding (a code like USD or
  /// SAR), shown beside amounts. Amounts themselves are unitless hundredths
  /// either way. Never derived from the interface language: it falls back to
  /// AppConfig.defaultCurrency only when the person has not picked one.
  String get currency => _p.getString('currency') ?? AppConfig.defaultCurrency;
  Future<void> setCurrency(String v) => _p.setString('currency', v);

  /// Expected pay on the next payday, for the Pro cash-flow forecast.
  /// The person's own number; 0 means they have not given one.
  int get expectedIncomeCents => _p.getInt('expectedIncome') ?? 0;
  Future<void> setExpectedIncomeCents(int v) =>
      _p.setInt('expectedIncome', v < 0 ? 0 : v);

  /// Savings goals. One is free, more are Pro; goals already created stay
  /// fully usable when Pro ends, so this list is never filtered by the
  /// entitlement.
  List<SavingsGoal> get goals => _decodeList('goals', SavingsGoal.fromJson);

  Future<void> setGoals(List<SavingsGoal> v) =>
      _p.setString('goals', jsonEncode([for (final g in v) g.toJson()]));

  /// Cached Pro entitlement. Read before RevenueCat answers (and kept when
  /// it cannot), so a subscriber is never locked out by a network failure
  /// and a non-subscriber is never let in by one either.
  bool get cachedPro => _p.getBool('is_premium') ?? false;
  Future<void> setCachedPro(bool v) => _p.setBool('is_premium', v);

  /// Decode a stored JSON list, dropping entries that no longer parse
  /// instead of crashing the app on open over one corrupt record. The
  /// person's remaining records are worth more than a clean failure.
  List<T> _decodeList<T>(String key, T Function(Map<String, Object?>) from) {
    final raw = _p.getString(key);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      final out = <T>[];
      for (final e in list) {
        try {
          if (e is Map) out.add(from(Map<String, Object?>.from(e)));
        } catch (_) {
          // One unreadable record is dropped; the rest still load.
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Map<String, Object?>? _decodeMap(String key) {
    final raw = _p.getString(key);
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw);
      return value is Map ? Map<String, Object?>.from(value) : null;
    } catch (_) {
      return null;
    }
  }

  /// The day of the month the pay period starts, 1 to 28.
  int get paydayDay => clampPayday(_p.getInt('payday') ?? 1);
  Future<void> setPaydayDay(int v) => _p.setInt('payday', clampPayday(v));

  /// Categories the person plans money into. Seeded on first open with the
  /// everyday ones, because an empty planner teaches nothing.
  List<Category> get categories {
    if (_p.getString('categories') == null) return seedCategories;
    final decoded = _decodeList('categories', Category.fromJson);
    return decoded.isEmpty ? seedCategories : decoded;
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
    final decoded = _decodeMap('plans');
    if (decoded != null) {
      try {
        return PlanBook.fromJson(decoded);
      } catch (_) {
        // Fall through to the migration below rather than crash on open.
      }
    }
    final migrated = _migratedPlans();
    _p.setString('plans', jsonEncode(migrated.toJson()));
    return migrated;
  }

  PlanBook _migratedPlans() {
    final book = <String, int>{};
    final now = clock.now();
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

  List<Entry> get entries => _decodeList('entries', Entry.fromJson);

  Future<void> setEntries(List<Entry> v) =>
      _p.setString('entries', jsonEncode([for (final e in v) e.toJson()]));

  /// Bills that come back every month. Empty until the person adds one: a
  /// guessed rent would be a number about their life that they never gave.
  List<Bill> get bills => _decodeList('bills', Bill.fromJson);

  Future<void> setBills(List<Bill> v) =>
      _p.setString('bills', jsonEncode([for (final b in v) b.toJson()]));

  /// How the person is paid. Defaults to the period's own payday day, so an
  /// app that has never been told still answers sensibly.
  PaySchedule get paySchedule {
    final decoded = _decodeMap('paySchedule');
    if (decoded == null) return PaySchedule.monthly(paydayDay);
    try {
      return PaySchedule.fromJson(decoded);
    } catch (_) {
      return PaySchedule.monthly(paydayDay);
    }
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
      try {
        final list = jsonDecode(raw);
        final eras = <({PaySchedule schedule, DateTime? since})>[];
        if (list is List) {
          for (final e in list) {
            try {
              final map = Map<String, Object?>.from(e as Map);
              eras.add((
                schedule: PaySchedule.fromJson(
                  Map<String, Object?>.from(map['schedule'] as Map),
                ),
                since: DateTime.tryParse((map['since'] as String?) ?? ''),
              ));
            } catch (_) {
              // Skip an unreadable era; the readable ones still frame dates.
            }
          }
        }
        if (eras.isNotEmpty) return eras;
      } catch (_) {
        // Corrupt eras fall back to the single current schedule below.
      }
    }
    // A store written by the first version of this feature kept one previous
    // schedule and one date; read it as the two eras it describes.
    final rawPrevious = _p.getString('paySchedulePrevious');
    final date = DateTime.tryParse(_p.getString('payScheduleChangedOn') ?? '');
    if (rawPrevious != null && date != null) {
      try {
        return [
          (
            schedule: PaySchedule.fromJson(
              Map<String, Object?>.from(jsonDecode(rawPrevious) as Map),
            ),
            since: null,
          ),
          (schedule: paySchedule, since: date),
        ];
      } catch (_) {
        // Unreadable previous schedule: current schedule alone frames dates.
      }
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
      await _saveEras([...eras, (schedule: v, since: clock.now())]);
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
  List<Debt> get debts => _decodeList('debts', Debt.fromJson);

  Future<void> setDebts(List<Debt> v) =>
      _p.setString('debts', jsonEncode([for (final d in v) d.toJson()]));

  /// Paydays the person marked as a bonus, by date. A label, not money: nothing
  /// is added to or taken from any category by marking one.
  Set<String> get bonusPaydays =>
      (_p.getStringList('bonusPaydays') ?? const <String>[]).toSet();

  /// The category a bonus payday was put towards, by date, for the person's own
  /// reference. The label alone moves no money.
  Map<String, String> get bonusTargets {
    final decoded = _decodeMap('bonusTargets');
    if (decoded == null) return const {};
    return {
      for (final e in decoded.entries)
        if (e.value is String) e.key: e.value as String,
    };
  }

  /// The amount the person plans to put from a bonus towards its category, in
  /// cents, by date. Their own number: never pre-filled from pay history or
  /// from an earlier bonus, and absent when they left the field empty.
  Map<String, int> get bonusAmounts {
    final decoded = _decodeMap('bonusAmounts');
    if (decoded == null) return const {};
    return {
      for (final e in decoded.entries)
        if (e.value is num) e.key: (e.value as num).toInt(),
    };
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

  /// Keyed by the full period-start date. Year-month alone collided for
  /// four-weekly periods, two of which can start in one calendar month: a
  /// bill marked paid in the first read as paid in the second.
  static String paidKey(DateTime periodStart, String billId) =>
      '${_dateKey(periodStart)}-$billId';

  /// The pre-fix year-month key, still honoured on read so a paid mark made
  /// by an older build is not lost in the period it was made for.
  static String legacyPaidKey(DateTime periodStart, String billId) =>
      '${periodStart.year}-${periodStart.month}-$billId';

  /// Keys that make up the person's budget. A backup file carries exactly
  /// these, nothing else: the cached Pro entitlement is deliberately not
  /// in a backup (a file must never grant Pro; Restore Purchases does
  /// that through the store), and no identifier leaves the phone.
  static const backupKeys = <String>[
    'locale',
    'currency',
    'payday',
    'expectedIncome',
    'categories',
    'plans',
    'entries',
    'bills',
    'goals',
    'debts',
    'paySchedule',
    'payScheduleEras',
    'paySchedulePrevious',
    'payScheduleChangedOn',
    'bonusPaydays',
    'bonusTargets',
    'bonusAmounts',
    'paidBills',
    'done',
    'lessonSteps',
    'rewardedLessons',
    'onboardingSeen',
    'paywallShown',
    'welcomePaywallShown',
  ];

  /// One free backup file: every budget figure on this phone as JSON the
  /// person can keep anywhere and restore on any phone. Competitors lock
  /// export behind Premium or lose data in a sync failure; a local app
  /// without restore would repeat the second failure, so this is free
  /// and complete, never a Pro feature.
  Map<String, Object?> exportBackup() => {
    'app': 'budgetplanner',
    'backupVersion': 1,
    'exportedAt': clock.now().toIso8601String(),
    'data': {
      for (final key in backupKeys)
        if (_p.get(key) != null) key: _p.get(key),
    },
  };

  /// Restore a backup made by [exportBackup]. Returns false and changes
  /// nothing when the file is not one of ours or a value has the wrong
  /// type: a bad file must never half-replace a real budget. On success
  /// the restored data replaces the current budget wholesale.
  Future<bool> importBackup(Map<String, Object?> backup) async {
    if (backup['app'] != 'budgetplanner' || backup['backupVersion'] != 1) {
      return false;
    }
    final data = backup['data'];
    if (data is! Map) return false;
    // Validate every value, with the type its key is stored as, before
    // touching anything: a backup with the wrong shape is refused
    // whole, never half-applied over a real budget.
    const intKeys = {'payday', 'expectedIncome'};
    const boolKeys = {'onboardingSeen', 'paywallShown', 'welcomePaywallShown'};
    const listKeys = {'bonusPaydays', 'paidBills', 'done', 'rewardedLessons'};
    for (final entry in data.entries) {
      final key = entry.key;
      if (key is! String || !backupKeys.contains(key)) return false;
      final value = entry.value;
      final ok = intKeys.contains(key)
          ? value is int
          : boolKeys.contains(key)
          ? value is bool
          : listKeys.contains(key)
          ? value is List && value.every((e) => e is String)
          : value is String;
      if (!ok) return false;
    }
    for (final key in backupKeys) {
      final value = data[key];
      if (value == null) {
        await _p.remove(key);
      } else if (value is String) {
        await _p.setString(key, value);
      } else if (value is int) {
        await _p.setInt(key, value);
      } else if (value is bool) {
        await _p.setBool(key, value);
      } else if (value is List) {
        await _p.setStringList(key, [for (final e in value) e as String]);
      }
    }
    localeChanges.value++;
    return true;
  }

  /// Clear expenses recorded inside [start, end) only. Bills, goals,
  /// debts, plans and lesson progress stay. The caller saves a backup
  /// file first and asks for explicit confirmation.
  Future<int> resetPeriod(DateTime start, DateTime end) async {
    final before = entries;
    final kept = [
      for (final e in before)
        if (e.date.isBefore(start) || !e.date.isBefore(end)) e,
    ];
    await setEntries(kept);
    return before.length - kept.length;
  }

  /// Clear all budget data: expenses, categories, plans, bills, goals,
  /// debts, pay schedule, bonuses, paid marks and lesson progress.
  /// Language, currency and the cached Pro entitlement stay, so the
  /// person is not locked out of what they paid for. The caller saves a
  /// backup file first and asks for explicit confirmation.
  Future<void> resetAllData() async {
    const keys = [
      'payday',
      'expectedIncome',
      'categories',
      'plans',
      'entries',
      'bills',
      'goals',
      'debts',
      'paySchedule',
      'payScheduleEras',
      'paySchedulePrevious',
      'payScheduleChangedOn',
      'bonusPaydays',
      'bonusTargets',
      'bonusAmounts',
      'paidBills',
      'done',
      'lessonSteps',
      'rewardedLessons',
    ];
    for (final key in keys) {
      await _p.remove(key);
    }
  }

  bool isBillPaid(DateTime periodStart, String billId) =>
      paidBills.contains(paidKey(periodStart, billId)) ||
      paidBills.contains(legacyPaidKey(periodStart, billId));

  Future<void> setBillPaid(DateTime periodStart, String billId, bool paid) {
    final next = paidBills;
    final key = paidKey(periodStart, billId);
    if (paid) {
      next.add(key);
    } else {
      next.remove(key);
      next.remove(legacyPaidKey(periodStart, billId));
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
    nameAr: 'الطعام والبقالة',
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
