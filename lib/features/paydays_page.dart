import 'package:material_ui/material_ui.dart';

import '../core/budget_math.dart';
import '../core/paydays.dart';
import '../core/period.dart';
import '../core/layout.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'package:clock/clock.dart';

/// The next four paydays and what falls due before each one.
///
/// This is a view, not an accounting change: no period is re-dated, no bill is
/// moved, and the only thing it can write is a bonus label on a date. It reads
/// bills by their real due date through the same helper the period screen uses,
/// so the two screens cannot disagree about when a bill lands.
class PaydaysPage extends StatefulWidget {
  const PaydaysPage({
    super.key,
    required this.store,
    required this.s,
    required this.today,
  });

  final Store store;
  final S s;
  final DateTime today;

  @override
  State<PaydaysPage> createState() => _PaydaysPageState();
}

class _PaydaysPageState extends State<PaydaysPage> {
  late List<Bill> bills = widget.store.bills;
  late Set<String> bonus = widget.store.bonusPaydays;
  late Map<String, String> targets = widget.store.bonusTargets;
  late Map<String, int> amounts = widget.store.bonusAmounts;
  late List<Category> categories = widget.store.categories;

  S get s => widget.s;

  List<DateTime> get paydays =>
      widget.store.paySchedule.nextPaydays(widget.today, count: 4);

  Future<void> setBonus(DateTime payday, String? categoryId) async {
    await widget.store.setBonusPayday(
      payday,
      categoryId: categoryId ?? '',
      bonus: categoryId != null,
    );
    if (!mounted) return;
    setState(() {
      bonus = widget.store.bonusPaydays;
      targets = widget.store.bonusTargets;
      amounts = widget.store.bonusAmounts;
    });
    // A fresh mark asks for the amount straight away, with an empty field: the
    // person's own number, never a guess from pay history.
    if (categoryId != null) await editAmount(payday);
  }

  /// The person's own plan amount for a bonus payday. Empty by default, and
  /// empty again if they clear it, which saves the label alone.
  Future<void> editAmount(DateTime payday) async {
    final key = Store.bonusKey(payday);
    final existing = amounts[key];
    final amount = TextEditingController(
      text: existing == null ? '' : s.money(existing),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('payday_bonus_amount_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('bonusAmount'),
              controller: amount,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: s.t('amount'),
                helperText: s.t('payday_bonus_amount_hint'),
                helperMaxLines: 4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    final text = amount.text.trim();
    int? cents;
    if (text.isNotEmpty) {
      try {
        cents = parseMoney(text);
      } catch (_) {
        return;
      }
    }
    await widget.store.setBonusAmount(payday, cents);
    if (!mounted) return;
    setState(() => amounts = widget.store.bonusAmounts);
  }

  String dateLabel(DateTime d) {
    const monthsEn = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const monthsAr = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final day = s.rtl
        ? '${d.day}'.replaceAllMapped(
            RegExp('[0-9]'),
            (m) => '0123456789'[int.parse(m[0]!)],
          )
        : '${d.day}';
    // One unit, so a wrapped line never separates a day from its month.
    return s.rtl
        ? '$day\u00A0${monthsAr[d.month - 1]}'
        : '$day\u00A0${monthsEn[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = paydays;
    // A 7-inch tablet in portrait is 600 to 719 dp wide and 960 tall: the page
    // only just overflows there, and a person on that device sees every line
    // that runs past the bottom. The schedule card drops its explanatory
    // paragraph and each payday card drops its repeated total, which leaves
    // the page fitting with room to spare instead of by a few pixels.
    final compact = isTabletWidth(context) && !isTwoPaneWidth(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('paydays_view_title'))),
      body: SafeArea(
        child: TwoPane(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          left: [
            if (!compact) ...[
              Text(
                s.t('paydays_view_intro'),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
            ],
            scheduleCard(theme, compact: compact),
          ],
          right: [
            const SizedBox(height: 12),
            for (var i = 0; i < days.length; i++)
              Card(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    compact ? 8 : 12,
                    8,
                    compact ? 8 : 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              dateLabel(days[i]),
                              style: theme.textTheme.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          // On the short screen the total sits on the date row
                          // instead of on a line of its own: the number the
                          // page promises, at no cost in height. If the row
                          // runs out of room the date gives way, not the total.
                          if (compact)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 8,
                              ),
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  s.money(_dueTotal(days, i)),
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ),
                          PopupMenuButton<String>(
                            key: ValueKey('bonus-${Store.bonusKey(days[i])}'),
                            tooltip: s.t('payday_mark_bonus'),
                            icon: const Icon(Icons.star_border, size: 20),
                            onSelected: (choice) {
                              if (choice == 'amount') {
                                editAmount(days[i]);
                                return;
                              }
                              setBonus(
                                days[i],
                                choice == 'none' ? null : choice,
                              );
                            },
                            itemBuilder: (context) => [
                              for (final c in categories)
                                PopupMenuItem(
                                  value: c.id,
                                  child: Text(c.name(s.code)),
                                ),
                              if (bonus.contains(Store.bonusKey(days[i])))
                                PopupMenuItem(
                                  value: 'amount',
                                  child: Text(s.t('payday_edit_amount')),
                                ),
                              if (bonus.contains(Store.bonusKey(days[i])))
                                PopupMenuItem(
                                  value: 'none',
                                  child: Text(s.t('payday_clear_bonus')),
                                ),
                            ],
                          ),
                        ],
                      ),
                      // The label sits on its own line: in a row beside the
                      // date it could not shrink, and a long category name
                      // overflowed the card on a narrow phone.
                      if (bonus.contains(Store.bonusKey(days[i])))
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            top: 2,
                            end: 4,
                          ),
                          child: Chip(
                            label: Text(
                              targets[Store.bonusKey(days[i])] == null
                                  ? s.t('payday_bonus')
                                  : '${s.t('payday_bonus')} · '
                                        '${_categoryName(targets[Store.bonusKey(days[i])]!)}',
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      if (amounts[Store.bonusKey(days[i])] != null)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            top: 2,
                            end: 4,
                          ),
                          child: Text(
                            '${s.t('payday_bonus_plan')} '
                            '${s.money(amounts[Store.bonusKey(days[i])]!)}',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      const SizedBox(height: 4),
                      ..._gap(theme, days, i, compact: compact),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _categoryName(String id) {
    for (final c in categories) {
      if (c.id == id) return c.name(s.code);
    }
    return id;
  }

  /// The bills between this payday and the next one.
  /// How the person is paid. The schedule is stored with the rest of their
  /// plan, so it survives a restart, and a change of cycle keeps the schedule
  /// it replaced so the periods already lived through keep their dates.
  Widget scheduleCard(ThemeData theme, {bool compact = false}) {
    final schedule = widget.store.paySchedule;
    final fourWeekly = schedule.cycle == PayCycle.fourWeekly;
    final anchor = schedule.anchor;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('pay_schedule_title'), style: theme.textTheme.titleMedium),
            if (!compact) ...[
              const SizedBox(height: 4),
              Text(
                s.t('pay_schedule_intro'),
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  key: const ValueKey('cycle-monthly'),
                  label: Text(s.t('pay_cycle_monthly')),
                  selected: !fourWeekly,
                  onSelected: (_) => chooseMonthly(),
                ),
                ChoiceChip(
                  key: const ValueKey('cycle-four-weekly'),
                  label: Text(s.t('pay_cycle_four_weekly')),
                  selected: fourWeekly,
                  onSelected: (_) => chooseFourWeekly(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              fourWeekly && anchor != null
                  ? s.f('payday_cycle_28', {'date': dateLabel(anchor)})
                  : s.f('payday_on', {'day': s.digits(schedule.dayOfMonth)}),
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> chooseMonthly() async {
    final schedule = widget.store.paySchedule;
    final field = TextEditingController(text: '${schedule.dayOfMonth}');
    final entered = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('payday_day')),
        content: TextField(
          key: const ValueKey('payday-day-field'),
          controller: field,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: s.t('payday_day'),
            helperText: s.t('payday_hint'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(field.text),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (entered == null) return;
    final day = int.tryParse(
      entered.trim().split('').map((c) {
        final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
        return i >= 0 ? '$i' : c;
      }).join(),
    );
    if (day == null || day < 1 || day > 28) return;
    await widget.store.setPaySchedule(PaySchedule.monthly(day));
    if (!mounted) return;
    setState(() {});
  }

  Future<void> chooseFourWeekly() async {
    final now = clock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.store.paySchedule.anchor ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
      helpText: s.t('pay_cycle_four_weekly'),
    );
    if (picked == null) return;
    await widget.store.setPaySchedule(PaySchedule.fourWeekly(picked));
    if (!mounted) return;
    setState(() {});
  }

  /// What is due between this payday and the next one: the number the page's
  /// headline promises, and the one the person came for.
  int _dueTotal(List<DateTime> days, int i) {
    final next = i + 1 < days.length
        ? days[i + 1]
        : widget.store.paySchedule.nextOnOrAfter(
            days[i].add(const Duration(days: 1)),
          );
    return billsBetween(
      days[i],
      next,
      bills,
    ).fold<int>(0, (sum, d) => sum + d.bill.cents);
  }

  List<Widget> _gap(
    ThemeData theme,
    List<DateTime> days,
    int i, {
    bool compact = false,
  }) {
    final next = i + 1 < days.length
        ? days[i + 1]
        : widget.store.paySchedule.nextOnOrAfter(
            days[i].add(const Duration(days: 1)),
          );
    final due = billsBetween(days[i], next, bills)
      ..sort((a, b) {
        final byDate = a.due.compareTo(b.due);
        return byDate != 0
            ? byDate
            : a.bill.name(s.code).compareTo(b.bill.name(s.code));
      });
    if (due.isEmpty) {
      return [Text(s.t('gap_bills_none'), style: theme.textTheme.bodyMedium)];
    }
    final total = due.fold<int>(0, (sum, d) => sum + d.bill.cents);
    return [
      for (final d in due)
        Row(
          children: [
            Expanded(
              child: Text(
                '${d.bill.name(s.code)} · ${dateLabel(d.due)}',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                s.money(d.bill.cents),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      // The same total appears under every payday, and on the short screen it
      // is the line that pushes the page past the bottom.
      if (!compact) ...[
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(s.t('gap_total'), style: theme.textTheme.bodyMedium),
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(s.money(total), style: theme.textTheme.titleSmall),
            ),
          ],
        ),
      ],
    ];
  }
}
