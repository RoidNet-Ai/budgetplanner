import 'package:material_ui/material_ui.dart';

import '../core/budget_math.dart';
import '../core/paydays.dart';
import '../core/period.dart';
import '../core/layout.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'add_expense.dart';
import 'categories_page.dart';
import 'date_label.dart';
import 'expenses_page.dart';
import 'paydays_page.dart';
import 'package:clock/clock.dart';

/// The budget page: one period, its categories and plans, and the way to
/// record spending in it. Bills, goals, reports and debts each live on
/// their own page now; this screen does one job.
///
/// The period starts on the payday the person set, not on the first of
/// the month, because that is the day their money arrives.
class PeriodTab extends StatefulWidget {
  const PeriodTab({super.key, required this.store, required this.s});
  final Store store;
  final S s;

  @override
  State<PeriodTab> createState() => _PeriodTabState();
}

class _PeriodTabState extends State<PeriodTab> {
  late List<Category> categories = widget.store.categories;
  late List<Entry> entries = widget.store.entries;
  late int payday = widget.store.paydayDay;
  late PlanBook plans = widget.store.plans;

  PeriodFrame get frame => widget.store.frame;

  /// The period on screen, moved by the arrows.
  late DateTime cursor = clock.now();

  S get s => widget.s;

  PeriodView get view => buildPeriod(
    categories: categories,
    entries: entries,
    paydayDay: payday,
    anyDay: cursor,
    plans: plans,
    frame: frame,
  );

  Future<void> save() async {
    await widget.store.setCategories(categories);
    await widget.store.setEntries(entries);
    await widget.store.setPaydayDay(payday);
  }

  String fmt(int cents) => s.money(cents);

  Future<void> editPlan(CategoryLine line) async {
    final controller = TextEditingController(
      text: line.plannedCents == 0 ? '' : fmt(line.plannedCents),
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(line.category.name(s.code)),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: s.t('planned_for_period'),
            hintText: '0.00',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (value == null) return;
    int cents;
    try {
      cents = value.trim().isEmpty ? 0 : parseMoney(value);
    } on ArgumentError {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
      return;
    }
    // Written against the period on screen, not against the category.
    await widget.store.setPlan(line.category.id, view.start, cents: cents);
    if (!mounted) return;
    setState(() => plans = widget.store.plans);
  }

  /// The date a new entry is recorded on: today when the period on
  /// screen holds today, otherwise its first day, so a spend logged
  /// while reviewing an older period lands in that period.
  DateTime get entryDate {
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    if (!today.isBefore(view.start) && today.isBefore(view.end)) return today;
    return view.start;
  }

  Future<void> addEntry() async {
    final result = await showAddExpense(
      context,
      s: s,
      categories: categories,
      date: entryDate,
    );
    if (result == null || !mounted) return;
    setState(() {
      entries = [
        ...entries,
        Entry(
          id: 'e${clock.now().microsecondsSinceEpoch}',
          categoryId: result.categoryId,
          cents: result.cents,
          date: entryDate,
        ),
      ];
    });
    await save();
  }

  Future<void> setPayday() async {
    final controller = TextEditingController(text: '$payday');
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('payday_day')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('payday_hint')),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '1-28'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    final parsed = int.tryParse(
      (value?.trim() ?? '').split('').map((c) {
        final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
        return i >= 0 ? '$i' : c;
      }).join(),
    );
    if (parsed == null) return;
    setState(() => payday = clampPayday(parsed));
    await save();
    if (widget.store.paySchedule.cycle == PayCycle.monthly) {
      await widget.store.setPaySchedule(PaySchedule.monthly(payday));
      if (mounted) setState(() {});
    }
  }

  String paydayLine() {
    final schedule = widget.store.paySchedule;
    final days = schedule.paydaysBetween(view.start, view.end);
    String label(DateTime d) => dateLabel(s, d);
    if (days.isEmpty) {
      final next = schedule.nextOnOrAfter(view.start);
      return s.f('paydays_none', {'date': label(next)});
    }
    if (days.length == 1) {
      return s.f('paydays_one', {'date': label(days.first)});
    }
    if (days.length == 2) {
      return s.f('paydays_two', {
        'date': label(days.first),
        'second': label(days.last),
      });
    }
    return s.f('paydays_more', {
      'count': s.digits(days.length),
      'dates': days.map(label).join(s.rtl ? ' و' : ', '),
    });
  }

  Future<void> openPaydays() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            PaydaysPage(store: widget.store, s: s, today: clock.now()),
      ),
    );
    if (mounted) setState(() {});
  }

  List<PeriodView> get history => periodHistory(
    categories: categories,
    entries: entries,
    paydayDay: payday,
    anyDay: cursor,
    count: 6,
    plans: plans,
    frame: frame,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = view;
    final history = historyCard(theme);
    final leftPane = <Widget>[
      Row(
        children: [
          IconButton(
            onPressed: () =>
                setState(() => cursor = frame.previous(view.start)),
            icon: Icon(s.rtl ? Icons.chevron_right : Icons.chevron_left),
            tooltip: s.t('previous_period'),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '${dateLabel(s, p.start)} \u2013 ${dateLabel(s, addDays(p.end, -1))}',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: setPayday,
                  child: Text(
                    widget.store.paySchedule.cycle == PayCycle.fourWeekly &&
                            widget.store.paySchedule.anchor != null
                        ? s.f('payday_cycle_28', {
                            'date': dateLabel(
                              s,
                              widget.store.paySchedule.anchor!,
                            ),
                          })
                        : s.f('payday_on', {'day': s.digits(payday)}),
                  ),
                ),
                InkWell(
                  onTap: openPaydays,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      paydayLine(),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => cursor = frame.next(view.start)),
            icon: Icon(s.rtl ? Icons.chevron_left : Icons.chevron_right),
            tooltip: s.t('next_period'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('left_this_period'), style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  fmt(p.availableCents),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: p.usedPercent / 100,
                minHeight: 12,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(height: 10),
              Text(
                s.f('planned_spent', {
                  'spent': fmt(p.spentCents),
                  'total': fmt(p.plannedCents),
                }),
                style: theme.textTheme.bodyLarge,
              ),
              if (p.overspentCount > 0) ...[
                const SizedBox(height: 4),
                Text(
                  _overspentLine(s, p.overspentCount),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ];
    final rightPane = <Widget>[
      const SizedBox(height: 16),
      for (final line in p.lines)
        Card(
          child: ListTile(
            onTap: () => editPlan(line),
            title: Text(
              line.category.name(s.code),
              style: theme.textTheme.titleMedium,
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.f('line_plan', {'planned': fmt(line.plannedCents)}),
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  s.f('line_spent', {'spent': fmt(line.spentCents)}),
                  style: theme.textTheme.bodyMedium,
                ),
                if (line.carriedCents != 0)
                  Text(
                    s.f('line_carried', {'carried': fmt(line.carriedCents)}),
                    style: theme.textTheme.bodyMedium,
                  ),
              ],
            ),
            trailing: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                fmt(line.availableCents),
                style: theme.textTheme.titleLarge?.copyWith(
                  color: line.overspent ? theme.colorScheme.error : null,
                ),
              ),
            ),
          ),
        ),
      const SizedBox(height: 16),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: const ValueKey('budget-add-expense'),
          onPressed: addEntry,
          icon: const Icon(Icons.add, size: 28),
          label: Text(s.t('add_spending')),
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          key: const ValueKey('budget-expenses-open'),
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ExpensesPage(store: widget.store, s: s),
              ),
            );
            if (mounted) {
              setState(() {
                entries = widget.store.entries;
                categories = widget.store.categories;
              });
            }
          },
          icon: const Icon(Icons.list_alt_outlined),
          label: Text(s.t('expenses_open')),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          key: const ValueKey('budget-categories-open'),
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => CategoriesPage(store: widget.store, s: s),
              ),
            );
            if (mounted) {
              setState(() {
                entries = widget.store.entries;
                categories = widget.store.categories;
              });
            }
          },
          icon: const Icon(Icons.category_outlined),
          label: Text(s.t('categories_open')),
        ),
      ),
    ];
    return TwoPane(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      // On a tablet the history belongs beside the summary it belongs to,
      // instead of hanging off the bottom of the categories column.
      left: [...leftPane, const SizedBox(height: 20), history],
      right: rightPane,
      phoneChildren: [
        ...leftPane,
        ...rightPane,
        const SizedBox(height: 20),
        history,
      ],
    );
  }

  Widget historyCard(ThemeData theme) {
    final rows = history;
    if (rows.length < 2) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('history_title'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(s.t('history_intro'), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            for (final row in rows)
              InkWell(
                key: ValueKey('history-${row.start.toIso8601String()}'),
                onTap: () => setState(() => cursor = row.start),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A tablet's left pane is narrower than a phone page, and
                      // a date beside two figures broke a word across two lines
                      // there. When the row cannot hold both, the figures take
                      // their own line.
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final date = Text(
                            dateLabel(s, row.start),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: row.start == view.start
                                  ? FontWeight.w700
                                  : null,
                            ),
                          );
                          final figures = Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '${fmt(row.spentCents)} / ${fmt(row.plannedCents)}',
                              style: theme.textTheme.bodyLarge,
                            ),
                          );
                          if (constraints.maxWidth < 300) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [date, figures],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: date),
                              figures,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: (row.usedPercent / 100).clamp(0.0, 1.0),
                        minHeight: 10,
                        borderRadius: BorderRadius.circular(5),
                        color: row.overspentCount > 0
                            ? theme.colorScheme.error
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _overspentLine(S s, int count) {
    if (!s.rtl) {
      final phrase = count == 1
          ? s.t('over_one')
          : count == 2
          ? s.t('over_two')
          : s.t('over_few').replaceAll('{count}', '$count');
      return '${s.t('overspent_prefix')} $phrase';
    }
    final phrase = s.arabicCount(
      count,
      one: s.t('over_one'),
      two: s.t('over_two'),
      few: s.t('over_few'),
      many: s.t('over_many'),
    );
    return '${s.t('overspent_prefix')} $phrase';
  }
}
