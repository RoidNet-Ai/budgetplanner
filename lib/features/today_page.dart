import 'package:material_ui/material_ui.dart';

import '../core/billing.dart';
import '../core/daily_budget.dart';
import '../core/period.dart';
import '../core/layout.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'add_expense.dart';
import 'bills_page.dart';
import 'date_label.dart';
import 'debts_page.dart';
import 'expenses_page.dart';
import 'forecast_page.dart';
import 'goals_page.dart';
import 'learn_tab.dart';
import 'paydays_page.dart';
import 'planner_tab.dart';
import 'reports_page.dart';
import 'package:clock/clock.dart';

/// The daily home: one number (safe to spend today), what was spent
/// today, the next bill, and one big action. Everything else is a
/// section tile into its own one-job page.
class TodayPage extends StatefulWidget {
  const TodayPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  S get s => widget.s;
  Store get store => widget.store;

  DailyBudget get daily {
    final now = clock.now();
    final period = buildPeriod(
      categories: store.categories,
      entries: store.entries,
      paydayDay: store.paydayDay,
      anyDay: now,
      plans: store.plans,
      frame: store.frame,
    );
    final upcoming = [
      for (final d in billsDueIn(
        period.start,
        store.paydayDay,
        store.bills,
        frame: store.frame,
      ))
        if (!store.isBillPaid(period.start, d.bill.id))
          UpcomingBill(bill: d.bill, due: d.due),
    ];
    return dailyBudget(
      period: period,
      entries: store.entries,
      upcoming: upcoming,
      today: now,
    );
  }

  Future<void> _addExpense() async {
    final result = await showAddExpense(
      context,
      s: s,
      categories: store.categories,
      date: clock.now(),
    );
    if (result == null || !mounted) return;
    final now = clock.now();
    await store.setEntries([
      ...store.entries,
      Entry(
        id: 'e${now.microsecondsSinceEpoch}',
        categoryId: result.categoryId,
        cents: result.cents,
        date: DateTime(now.year, now.month, now.day),
      ),
    ]);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(s.t('expense_saved'))));
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  /// The eight most recent expenses, newest first: the row a user expects on
  /// the home page, and at tablet width the thing that keeps the two panes from
  /// ending at wildly different heights.
  List<Entry> get _recentEntries {
    final all = [...store.entries]..sort((a, b) => b.date.compareTo(a.date));
    return all.take(8).toList();
  }

  String _categoryName(String id) {
    for (final c in store.categories) {
      if (c.id == id) return c.name(s.code);
    }
    return id;
  }

  int? get _nextLockedLesson {
    if (Billing.isPro.value) return null;
    for (var i = 1; i <= lessonCount; i++) {
      if (!lessonOpen(store, i)) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = daily;
    final currency = store.currency;
    final locked = _nextLockedLesson;
    return TwoPane(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      left: [
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('safe_today'), style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    currency.isEmpty
                        ? s.money(d.safeTodayCents)
                        : '${s.money(d.safeTodayCents)} $currency',
                    key: const ValueKey('safe-today-amount'),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: d.safeTodayCents < 0
                          ? theme.colorScheme.error
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.f('safe_today_note', {'days': s.digits(d.daysRemaining)}),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _mini(
                        theme,
                        s.t('spent_today'),
                        s.money(d.spentTodayCents),
                      ),
                    ),
                    Expanded(
                      child: _mini(
                        theme,
                        s.t('left_period_short'),
                        s.money(d.availableCents),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const ValueKey('today-add-expense'),
            onPressed: _addExpense,
            icon: const Icon(Icons.add, size: 28),
            label: Text(s.t('add_expense')),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            key: const ValueKey('today-next-bill'),
            leading: const Icon(Icons.receipt_long_outlined, size: 32),
            title: Text(s.t('next_bill'), style: theme.textTheme.titleMedium),
            // One string, no hard break: the line wraps where the device and
            // the text scale put it, which is what a localized line has to do.
            // The date is short ("28 Dec") so the whole unit fits the narrow
            // pane instead of being broken inside the month.
            subtitle: Text(
              d.nextBill == null
                  ? s.t('no_next_bill')
                  : s.f('next_bill_line', {
                      'name': d.nextBill!.bill.name(s.code),
                      'amount': s.money(d.nextBill!.bill.cents),
                      'date': shortDateLabel(s, d.nextBill!.due),
                    }),
              style: theme.textTheme.bodyLarge,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(BillsPage(store: store, s: s)),
          ),
        ),
        if (locked != null) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              key: const ValueKey('today-rewarded-card'),
              leading: const Icon(Icons.ondemand_video_outlined, size: 32),
              title: Text(
                s.t('rewarded_card_title'),
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                s.t('rewarded_card_body'),
                style: theme.textTheme.bodyMedium,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  _open(LessonPage(s: s, store: store, number: locked)),
            ),
          ),
        ],
        // Tablet width only. The two panes are independent lists and each ends
        // where its content ends, so at 800dp the left pane stopped after one
        // bill card while the right ran on - half the home screen blank, which
        // is what a tablet user sees too. The recent list is the row that page
        // is missing, built from the same tile the expenses page uses: no new
        // card type, no new section.
        if (isTwoPaneWidth(context)) ...[
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              s.t('expenses_title'),
              style: theme.textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: 8),
          for (final e in _recentEntries)
            Card(
              child: ListTile(
                key: ValueKey('today-recent-${e.id}'),
                title: Text(
                  _categoryName(e.categoryId),
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: Text(dateLabel(s, e.date)),
                trailing: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    s.money(e.cents),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                onTap: () => _open(ExpensesPage(store: store, s: s)),
              ),
            ),
        ],
      ],
      right: [
        const SizedBox(height: 20),
        _section(
          theme,
          Icons.list_alt_outlined,
          s.t('expenses_title'),
          () => _open(ExpensesPage(store: store, s: s)),
          keyName: 'today-section-expenses',
        ),
        _section(
          theme,
          Icons.receipt_long_outlined,
          s.t('section_bills'),
          () => _open(BillsPage(store: store, s: s)),
          keyName: 'today-section-bills',
        ),
        _section(
          theme,
          Icons.savings_outlined,
          s.t('section_goals'),
          () => _open(GoalsPage(store: store, s: s)),
          keyName: 'today-section-goals',
        ),
        _section(
          theme,
          Icons.bar_chart_outlined,
          s.t('section_reports'),
          () => _open(ReportsPage(store: store, s: s)),
          keyName: 'today-section-reports',
        ),
        _section(
          theme,
          Icons.trending_up_outlined,
          s.t('section_forecast'),
          () => _open(ForecastPage(store: store, s: s)),
          // A chip that says the feature is paid, shown to the person who has
          // already paid for it, is wrong twice: misleading in the app and
          // promotion on a store screenshot.
          pro: Billing.gating,
          keyName: 'today-section-forecast',
        ),
        _section(
          theme,
          Icons.account_balance_outlined,
          s.t('section_debts'),
          () => _open(DebtsPage(store: store, s: s)),
          keyName: 'today-section-debts',
        ),
        _section(
          theme,
          Icons.calendar_month_outlined,
          s.t('section_paydays'),
          () => _open(PaydaysPage(store: store, s: s, today: clock.now())),
          keyName: 'today-section-paydays',
        ),
        _section(
          theme,
          Icons.calculate_outlined,
          s.t('section_calc'),
          () => _open(
            Scaffold(
              appBar: AppBar(title: Text(s.t('tab_calc'))),
              body: PlannerTab(s: s),
            ),
          ),
          keyName: 'today-section-calc',
        ),
      ],
    );
  }

  Widget _mini(ThemeData theme, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodyMedium),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(value, style: theme.textTheme.titleLarge),
        ),
      ],
    );
  }

  Widget _section(
    ThemeData theme,
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool pro = false,
    required String keyName,
  }) {
    return Card(
      child: ListTile(
        // A stable key per section tile: capture and test tools open a
        // section by key, so a mirrored RTL layout can never send a tap
        // to the wrong card (Arabic bills tile, tablet width, 2026-12-21).
        key: ValueKey(keyName),
        leading: Icon(icon, size: 30),
        title: Text(label, style: theme.textTheme.titleMedium),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A Pro reader gets no badge on a feature they already have: it is
            // the tier boundary drawn on their own screen, and a store frame may
            // not draw it either.
            if (pro && !Billing.isPro.value)
              Chip(
                label: Text(s.t('pro_tag')),
                visualDensity: VisualDensity.compact,
              ),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}
