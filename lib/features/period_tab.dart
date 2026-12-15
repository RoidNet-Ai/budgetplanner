import 'package:material_ui/material_ui.dart';

import '../core/budget_math.dart';
import '../core/paydays.dart';
import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'debts_page.dart';
import 'paydays_page.dart';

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
  late List<Bill> bills = widget.store.bills;
  late Set<String> paidBills = widget.store.paidBills;
  late PlanBook plans = widget.store.plans;

  /// Where this store's periods begin and end: a day of the month, or 28 days
  /// from the payday the person gave.
  PeriodFrame get frame => widget.store.frame;

  /// The period on screen, moved by the arrows.
  late DateTime cursor = DateTime.now();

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

  /// Money in the digits this locale uses. The period screen used Latin
  /// figures in Arabic sentences while the dates were Arabic-Indic, which reads
  /// as two systems on one screen.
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
    // Written against the period on screen, not against the category: a plan
    // set while looking at an older period belongs to that period, and later
    // periods inherit it until they are given one of their own.
    await widget.store.setPlan(
      line.category.id,
      view.start,
      cents: cents,
    );
    if (!mounted) return;
    setState(() => plans = widget.store.plans);
  }

  /// The date a new entry is recorded on.
  ///
  /// Today when the period on screen holds today, which is the ordinary case.
  /// When it does not, the first day of the period on screen: a spend recorded
  /// while looking at an older period belongs to that period, and dating it
  /// today would put it in a period the person was not looking at. The dialog
  /// states the date, so the choice is visible before saving.
  DateTime get entryDate {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (!today.isBefore(view.start) && today.isBefore(view.end)) return today;
    return view.start;
  }

  Future<void> addEntry() async {
    if (categories.isEmpty) return;
    var categoryId = categories.first.id;
    final amount = TextEditingController();
    final when = entryDate;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          // The date the entry lands on, in the title: without it a spend
          // recorded while an older period is open silently lands in today's.
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.t('add_spending')),
              Text(
                s.f('recorded_on', {'date': _dateLabel(when)}),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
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
                // The button stretches to the dialog and its row is 274 wide
                // on a phone; a category name plus the arrow overflowed it.
                isExpanded: true,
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
    // Arabic-Indic digits parse too: the field shows the day in the
    // locale's digits, so typing them back must not silently do nothing.
    final parsed = int.tryParse(
      (value?.trim() ?? '').split('').map((c) {
        final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
        return i >= 0 ? '$i' : c;
      }).join(),
    );
    if (parsed == null) return;
    setState(() => payday = clampPayday(parsed));
    await save();
    // Keep the stored monthly schedule in step, or the frame keeps
    // starting periods on the old day while this screen names the new one.
    if (widget.store.paySchedule.cycle == PayCycle.monthly) {
      await widget.store.setPaySchedule(PaySchedule.monthly(payday));
      if (mounted) setState(() {});
    }
  }

  /// The sentence about paydays in the period on screen.
  String paydayLine() {
    final schedule = widget.store.paySchedule;
    final days = schedule.paydaysBetween(view.start, view.end);
    String label(DateTime d) => _dateLabel(d);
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

  Future<void> openDebts() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DebtsPage(store: widget.store, s: s),
      ),
    );
    if (!mounted) return;
    setState(() {});
  }

  Future<void> openPaydays() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            PaydaysPage(store: widget.store, s: s, today: DateTime.now()),
      ),
    );
    if (!mounted) return;
    setState(() {});
  }

  /// The periods behind the one on screen, with the newest last.
  List<PeriodView> get history => periodHistory(
    categories: categories,
    entries: entries,
    paydayDay: payday,
    anyDay: cursor,
    count: 6,
    plans: plans,
    frame: frame,
  );

  /// The bills that fall inside the period on screen, earliest first.
  List<DueBill> get billsDue =>
      billsDueIn(view.start, payday, bills, frame: frame);

  bool isPaid(Bill bill) => widget.store.isBillPaid(view.start, bill.id);

  Future<void> togglePaid(Bill bill) async {
    final now = !isPaid(bill);
    await widget.store.setBillPaid(view.start, bill.id, now);
    if (!mounted) return;
    setState(() => paidBills = widget.store.paidBills);
  }

  Future<void> addBill() => editBill(null);

  /// Add a bill, or change one that exists. A bill you cannot correct is a bill
  /// you delete and retype, which loses its paid mark for the period.
  Future<void> editBill(Bill? existing) async {
    final name = TextEditingController(text: existing?.name(s.code) ?? '');
    final amount = TextEditingController(
      text: existing == null ? '' : fmt(existing.cents),
    );
    final day = TextEditingController(
      text: existing == null
          ? s.digits(1)
          : s.digits(existing.dayOfMonth),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t(existing == null ? 'add_bill' : 'edit_bill')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('billName'),
              controller: name,
              decoration: InputDecoration(labelText: s.t('bill_name')),
            ),
            TextField(
              key: const ValueKey('billAmount'),
              controller: amount,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: s.t('amount'),
                helperText: s.t('two_decimals'),
              ),
            ),
            TextField(
              key: const ValueKey('billDay'),
              controller: day,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('bill_day')),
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
    final label = name.text.trim();
    int cents;
    int dueDay;
    try {
      cents = parseMoney(amount.text);
      dueDay = int.parse(
        day.text.trim().split('').map((c) {
          final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
          return i >= 0 ? '$i' : c;
        }).join(),
      );
    } catch (_) {
      return;
    }
    if (label.isEmpty || cents <= 0 || dueDay < 1 || dueDay > 31) return;
    final bill = Bill(
      id: existing?.id ?? 'bill${DateTime.now().microsecondsSinceEpoch}',
      nameEn: label,
      nameAr: label,
      categoryId:
          existing?.categoryId ??
          (categories.isEmpty ? 'home' : categories.first.id),
      cents: cents,
      dayOfMonth: dueDay,
    );
    final next = existing == null
        ? [...bills, bill]
        : [
            for (final b in bills)
              if (b.id == existing.id) bill else b,
          ];
    await widget.store.setBills(next);
    if (!mounted) return;
    setState(() => bills = next);
  }

  Future<void> deleteBill(Bill bill) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(bill.name(s.code)),
        content: Text(s.t('delete_bill')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('delete')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final next = bills.where((b) => b.id != bill.id).toList();
    await widget.store.setBills(next);
    if (!mounted) return;
    setState(() => bills = next);
  }

  /// The bills card: what falls due in this period and what is still to pay.
  Widget billsCard(ThemeData theme) {
    final due = billsDue;
    final left = due
        .where((d) => !isPaid(d.bill))
        .fold<int>(0, (sum, d) => sum + d.bill.cents);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.t('bills_title'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: addBill,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(s.t('add_bill')),
                ),
              ],
            ),
            if (due.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8, right: 8, left: 8),
                child: Text(s.t('no_bills'), style: theme.textTheme.bodySmall),
              )
            else ...[
              Text(s.t('bills_intro'), style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              for (final d in due)
                ListTile(
                  key: ValueKey('bill-${d.bill.id}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Checkbox(
                    value: isPaid(d.bill),
                    onChanged: (_) => togglePaid(d.bill),
                  ),
                  title: Text(d.bill.name(s.code)),
                  subtitle: Text(
                    s.f('bill_due_on', {'date': _dateLabel(d.due)}),
                  ),
                  trailing: SizedBox(
                    width: 92,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        fmt(d.bill.cents),
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ),
                  onTap: () => editBill(d.bill),
                  onLongPress: () => deleteBill(d.bill),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 4, right: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.t('bills_left'),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        fmt(left),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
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
                () => cursor = frame.previous(view.start),
              ),
              // An icon is not mirrored by Directionality, so the arrow that
              // means "back" has to be chosen for the direction.
              icon: Icon(s.rtl ? Icons.chevron_right : Icons.chevron_left),
              tooltip: s.t('previous_period'),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    // En dash, not a hyphen: it is the mark for a range, and
                    // the bundled face carries it (checked in
                    // test/glyph_coverage_test.dart).
                    '${_dateLabel(p.start)} \u2013 ${_dateLabel(addDays(p.end, -1))}',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: setPayday,
                    // A four-weekly period does not start on a day of the
                    // month, so saying "starts on day 25" beside a period that
                    // starts on 26 November is the screen contradicting itself.
                    child: Text(
                      widget.store.paySchedule.cycle == PayCycle.fourWeekly &&
                              widget.store.paySchedule.anchor != null
                          ? s.f('payday_cycle_28', {
                              'date': _dateLabel(
                                widget.store.paySchedule.anchor!,
                              ),
                            })
                          : s.f('payday_on', {
                              'day': s.digits(payday),
                            }),
                    ),
                  ),
                  // How many paydays land in this period, and which. A person
                  // paid every four weeks has one period a year with two, and
                  // nothing else on this screen could show them that.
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
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => setState(
                () => cursor = frame.next(view.start),
              ),
              icon: Icon(s.rtl ? Icons.chevron_left : Icons.chevron_right),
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
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        fmt(p.availableCents),
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: p.usedPercent / 100),
                const SizedBox(height: 8),
                Text(
                  s.f('planned_spent', {
                    'spent': fmt(p.spentCents),
                    'total': fmt(p.plannedCents),
                  }),
                  style: theme.textTheme.bodySmall,
                ),
                if (p.overspentCount > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    _overspentLine(s, p.overspentCount),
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
        billsCard(theme),
        const SizedBox(height: 12),
        for (final line in p.lines)
          Card(
            child: ListTile(
              onTap: () => editPlan(line),
              title: Text(line.category.name(s.code)),
              // One figure per line. A middot or a comma between two Arabic
              // numbers reads as another digit, so the separator cannot be
              // punctuation; the line break is the separator.
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.f('line_plan', {
                      'planned': fmt(line.plannedCents),
                    }),
                  ),
                  Text(s.f('line_spent', {'spent': fmt(line.spentCents)})),
                  if (line.carriedCents != 0)
                    Text(
                      s.f('line_carried', {'carried': fmt(line.carriedCents)}),
                    ),
                ],
              ),
              trailing: SizedBox(
                width: 92,
                // Left to right, so a negative amount keeps its sign on the
                // number instead of trailing at the end of an RTL line.
                child: Directionality(
                  textDirection: TextDirection.ltr,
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
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: addEntry,
          icon: const Icon(Icons.add),
          label: Text(s.t('add_spending')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: openDebts,
          icon: const Icon(Icons.account_balance_outlined),
          label: Text(s.t('debts_open')),
        ),
        const SizedBox(height: 16),
        historyCard(theme),
      ],
    );
  }

  /// The same plan across the periods behind this one.
  ///
  /// One period answers "how much is left". Several answer "does this plan
  /// work", which is the question the person actually has. The newest period is
  /// the one on screen, so it is marked rather than repeated silently.
  Widget historyCard(ThemeData theme) {
    final rows = history;
    if (rows.length < 2) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('history_title'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(s.t('history_intro'), style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final row in rows)
              InkWell(
                key: ValueKey('history-${row.start.toIso8601String()}'),
                // The arrows are not the only way back: a period in this list
                // is a place the person can open, and the list is the only
                // place that shows which periods exist.
                onTap: () => setState(() => cursor = row.start),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _dateLabel(row.start),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: row.start == view.start
                                    ? FontWeight.w700
                                    : null,
                              ),
                            ),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '${fmt(row.spentCents)} / ${fmt(row.plannedCents)}',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: (row.usedPercent / 100).clamp(0.0, 1.0),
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

  /// The day and the month by name. A slash between two numerals is a
  /// separator some Arabic fonts do not carry, and "٢٥/١١" reads as a date only
  /// if you already know the order.
  /// The overspent line, with the count agreeing with its noun in Arabic and
  /// the numeral in the digits the rest of the Arabic screen uses.
  String _overspentLine(S s, int count) {
    if (!s.rtl) {
      // English needs no agreement beyond singular and plural, but it uses the
      // same five keys so neither locale can drift from the other.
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

  String _dateLabel(DateTime d) {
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
    final day = s.digits(d.day);
    // A date is one unit: a non-breaking space keeps the day and its month
    // together when the line wraps, which a narrow phone will otherwise do.
    return s.rtl
        ? '$day\u00A0${monthsAr[d.month - 1]}'
        : '$day\u00A0${monthsEn[d.month - 1]}';
  }
}

