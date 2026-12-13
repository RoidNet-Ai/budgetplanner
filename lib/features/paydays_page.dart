import 'package:material_ui/material_ui.dart';

import '../core/paydays.dart';
import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';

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
    });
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
            (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)],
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
    return Scaffold(
      appBar: AppBar(title: Text(s.t('paydays_view_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(s.t('paydays_view_intro'), style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            for (var i = 0; i < days.length; i++)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              dateLabel(days[i]),
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          if (bonus.contains(Store.bonusKey(days[i])))
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 4),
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
                          PopupMenuButton<String>(
                            key: ValueKey('bonus-${Store.bonusKey(days[i])}'),
                            tooltip: s.t('payday_mark_bonus'),
                            icon: const Icon(Icons.star_border, size: 20),
                            onSelected: (choice) => setBonus(
                              days[i],
                              choice == 'none' ? null : choice,
                            ),
                            itemBuilder: (context) => [
                              for (final c in categories)
                                PopupMenuItem(
                                  value: c.id,
                                  child: Text(c.name(s.code)),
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
                      const SizedBox(height: 4),
                      ..._gap(theme, days, i),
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
  List<Widget> _gap(ThemeData theme, List<DateTime> days, int i) {
    final next = i + 1 < days.length
        ? days[i + 1]
        : widget.store.paySchedule.nextOnOrAfter(
            days[i].add(const Duration(days: 1)),
          );
    final due = billsBetween(days[i], next, bills);
    if (due.isEmpty) {
      return [
        Text(s.t('gap_bills_none'), style: theme.textTheme.bodySmall),
      ];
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
              child: Text(s.money(d.bill.cents), style: theme.textTheme.bodyMedium),
            ),
          ],
        ),
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(
            child: Text(s.t('gap_total'), style: theme.textTheme.bodySmall),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(s.money(total), style: theme.textTheme.titleSmall),
          ),
        ],
      ),
    ];
  }
}
