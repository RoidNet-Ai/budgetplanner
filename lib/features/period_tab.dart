import 'package:material_ui/material_ui.dart';

import '../core/budget_math.dart';
import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';

/// The pay-period screen: what this period plans, what it has spent, and what
/// is left, category by category.
///
/// The period starts on the payday the person set, not on the first of the
/// month, because that is the day their money arrives. Everything on this
/// screen is arithmetic over integer hundredths; the drawing adds no numbers of
/// its own.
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

  /// The period on screen, moved by the arrows.
  late DateTime cursor = DateTime.now();

  S get s => widget.s;

  PeriodView get view => buildPeriod(
    categories: categories,
    entries: entries,
    paydayDay: payday,
    anyDay: cursor,
  );

  Future<void> save() async {
    await widget.store.setCategories(categories);
    await widget.store.setEntries(entries);
    await widget.store.setPaydayDay(payday);
  }

  String fmt(int cents) => money(cents);

  Future<void> editPlan(CategoryLine line) async {
    final controller = TextEditingController(
      text: line.category.plannedCents == 0
          ? ''
          : fmt(line.category.plannedCents),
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
    setState(() {
      categories = [
        for (final c in categories)
          c.id == line.category.id ? c.copyWith(plannedCents: cents) : c,
      ];
    });
    await save();
  }

  Future<void> addEntry() async {
    if (categories.isEmpty) return;
    var categoryId = categories.first.id;
    final amount = TextEditingController();
    final when = DateTime.now();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(s.t('add_spending')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.t('amount'),
                  hintText: '0.00',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: categoryId,
                decoration: InputDecoration(labelText: s.t('category')),
                items: [
                  for (final c in categories)
                    DropdownMenuItem(value: c.id, child: Text(c.name(s.code))),
                ],
                onChanged: (v) => setDialog(() => categoryId = v ?? categoryId),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    int cents;
    try {
      cents = parseMoney(amount.text);
    } on ArgumentError {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
      return;
    }
    setState(() {
      entries = [
        ...entries,
        Entry(
          id: 'e${DateTime.now().microsecondsSinceEpoch}',
          categoryId: categoryId,
          cents: cents,
          date: when,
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
    final parsed = int.tryParse(value?.trim() ?? '');
    if (parsed == null) return;
    setState(() => payday = clampPayday(parsed));
    await save();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = view;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => setState(
                () => cursor = DateTime(cursor.year, cursor.month - 1, 15),
              ),
              icon: const Icon(Icons.chevron_left),
              tooltip: s.t('previous_period'),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    '${_dateLabel(p.start)} — ${_dateLabel(p.end)}',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: setPayday,
                    child: Text(s.f('payday_on', {'day': '$payday'})),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => setState(
                () => cursor = DateTime(cursor.year, cursor.month + 1, 15),
              ),
              icon: const Icon(Icons.chevron_right),
              tooltip: s.t('next_period'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.t('left_this_period'),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      fmt(p.availableCents),
                      style: theme.textTheme.headlineSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: p.usedPercent / 100),
                const SizedBox(height: 8),
                Text(
                  s.f('planned_spent', {
                    'planned': fmt(p.plannedCents),
                    'spent': fmt(p.spentCents),
                  }),
                  style: theme.textTheme.bodySmall,
                ),
                if (p.overspentCount > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    s.f('overspent_categories', {
                      'count': '${p.overspentCount}',
                    }),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final line in p.lines)
          Card(
            child: ListTile(
              onTap: () => editPlan(line),
              title: Text(line.category.name(s.code)),
              subtitle: Text(
                s.f('line_detail', {
                  'planned': fmt(line.category.plannedCents),
                  'spent': fmt(line.spentCents),
                  'carried': fmt(line.carriedCents),
                }),
              ),
              trailing: SizedBox(
                width: 92,
                child: Text(
                  fmt(line.availableCents),
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: line.overspent ? theme.colorScheme.error : null,
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: addEntry,
          icon: const Icon(Icons.add),
          label: Text(s.t('add_spending')),
        ),
      ],
    );
  }

  String _dateLabel(DateTime d) => s.rtl
      ? '${_arabicDigits(d.day)}/${_arabicDigits(d.month)}'
      : '${d.day}/${d.month}';
}

String _arabicDigits(int value) => '$value'.split('').map((c) {
  final d = int.tryParse(c);
  return d == null ? c : '٠١٢٣٤٥٦٧٨٩'[d];
}).join();
