import 'package:material_ui/material_ui.dart';

import '../core/budget_math.dart';
import '../core/layout.dart';
import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'date_label.dart';
import 'package:clock/clock.dart';

/// Monthly bills on their own page: what falls due this period, the paid
/// tick, and what is still to pay. One job per page.
class BillsPage extends StatefulWidget {
  const BillsPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;

  @override
  State<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends State<BillsPage> {
  late List<Bill> bills = widget.store.bills;
  S get s => widget.s;

  DateTime get periodStart => widget.store.frame.startOf(clock.now());

  List<DueBill> get due => billsDueIn(
    periodStart,
    widget.store.paydayDay,
    bills,
    frame: widget.store.frame,
  );

  bool isPaid(Bill bill) => widget.store.isBillPaid(periodStart, bill.id);

  Future<void> togglePaid(Bill bill) async {
    await widget.store.setBillPaid(periodStart, bill.id, !isPaid(bill));
    if (mounted) setState(() {});
  }

  Future<void> editBill(Bill? existing) async {
    final categories = widget.store.categories;
    final name = TextEditingController(text: existing?.name(s.code) ?? '');
    final amount = TextEditingController(
      text: existing == null ? '' : s.money(existing.cents),
    );
    final day = TextEditingController(
      text: existing == null ? s.digits(1) : s.digits(existing.dayOfMonth),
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
      id: existing?.id ?? 'bill${clock.now().microsecondsSinceEpoch}',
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
    if (mounted) setState(() => bills = next);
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
    if (mounted) setState(() => bills = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dueBills = due;
    final left = dueBills
        .where((d) => !isPaid(d.bill))
        .fold<int>(0, (sum, d) => sum + d.bill.cents);
    // The right pane carried one number and a button, and at ten inches that is
    // half a page of nothing. The three figures below are the ones a person
    // asks for when they open this page: what the period costs in total, how
    // much of it is already paid, and when the next one falls due. All three
    // are already computed for the list on the left.
    final total = dueBills.fold<int>(0, (sum, d) => sum + d.bill.cents);
    final paid = total - left;
    final unpaid = dueBills.where((d) => !isPaid(d.bill)).toList();
    final nextDue = unpaid.isEmpty
        ? null
        : unpaid.map((d) => d.due).reduce((a, b) => a.isBefore(b) ? a : b);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bills_title'))),
      body: SafeArea(
        child: TwoPane(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          left: [
            Text(s.t('bills_intro'), style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            if (dueBills.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    s.t('no_bills'),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              )
            else ...[
              for (final d in dueBills)
                Card(
                  // The row is laid out by hand rather than by ListTile: a
                  // ListTile hands its trailing widget the whole tile width,
                  // and an amount plus two icon buttons took nearly all of it,
                  // squeezing the bill name to one character per line. Here the
                  // name keeps the width that is left, and the amount sits over
                  // the two buttons instead of beside them.
                  child: InkWell(
                    key: ValueKey('bill-${d.bill.id}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => editBill(d.bill),
                    onLongPress: () => deleteBill(d.bill),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 8, 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Checkbox(
                                value: isPaid(d.bill),
                                onChanged: (_) => togglePaid(d.bill),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.bill.name(s.code),
                                      style: theme.textTheme.titleMedium,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      s.f('bill_due_on', {
                                        'date': dateLabel(s, d.due),
                                      }),
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      s.money(d.bill.cents),
                                      style: theme.textTheme.titleLarge,
                                    ),
                                  ),
                                  // On a phone the two actions stay under the
                                  // amount, as they always were. A tablet has room
                                  // for their words, and a word beside the icon
                                  // needs a line of its own: squeezed into this
                                  // column it took the width the bill name needs.
                                  if (!isTabletWidth(context))
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        RowAction(
                                          key: ValueKey(
                                            'bill-edit-${d.bill.id}',
                                          ),
                                          icon: Icons.edit_outlined,
                                          label: s.t('edit'),
                                          onPressed: () => editBill(d.bill),
                                        ),
                                        RowAction(
                                          key: ValueKey(
                                            'bill-delete-${d.bill.id}',
                                          ),
                                          icon: Icons.delete_outline,
                                          label: s.t('delete'),
                                          onPressed: () => deleteBill(d.bill),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ],
                          ),
                          if (isTabletWidth(context))
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 48,
                                end: 4,
                                top: 4,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  RowAction(
                                    key: ValueKey('bill-edit-${d.bill.id}'),
                                    icon: Icons.edit_outlined,
                                    label: s.t('edit'),
                                    onPressed: () => editBill(d.bill),
                                  ),
                                  RowAction(
                                    key: ValueKey('bill-delete-${d.bill.id}'),
                                    icon: Icons.delete_outline,
                                    label: s.t('delete'),
                                    onPressed: () => deleteBill(d.bill),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ],
          right: [
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.t('bills_left'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    s.money(left),
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(s.t('bills_total'),
                      style: theme.textTheme.bodyMedium),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(s.money(total),
                      style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(s.t('bills_paid_sum'),
                      style: theme.textTheme.bodyMedium),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(s.money(paid),
                      style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(s.t('bills_next_due'),
                      style: theme.textTheme.bodyMedium),
                ),
                Text(
                  nextDue == null ? '-' : dateLabel(s, nextDue),
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('bill-add'),
                onPressed: () => editBill(null),
                icon: const Icon(Icons.add),
                label: Text(s.t('add_bill')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
