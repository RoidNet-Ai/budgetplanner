import 'package:material_ui/material_ui.dart';

import '../core/billing.dart';
import '../core/budget_math.dart';
import '../core/insights.dart';
import '../core/debt.dart';
import '../core/layout.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'paywall_page.dart';
import 'package:clock/clock.dart';

/// The debts the person is paying off, and what the interest costs.
///
/// The arithmetic is in core/debt.dart and the convention is stated on this
/// screen: interest once a month on the balance at the start of the month, at
/// one twelfth of the annual rate, payment off after it. A flat rate quoted on
/// the original principal gives a much smaller number, so a screen that did not
/// say which it uses would be misleading whichever one it picked.
class DebtsPage extends StatefulWidget {
  const DebtsPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;

  @override
  State<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends State<DebtsPage> {
  late List<Debt> debts = widget.store.debts;
  int extraCents = 0;

  S get s => widget.s;

  String fmt(int cents) => s.money(cents);

  /// Months in words, agreeing with the number in Arabic.
  String monthsLine(int n) => s.rtl
      ? s.arabicCount(
          n,
          one: s.t('debt_month_one'),
          two: s.t('debt_month_two'),
          few: s.t('debt_month_few'),
          many: s.t('debt_month_many'),
        )
      : '$n ${s.t('debt_month_few').replaceAll('{count}', '').trim()}';

  Future<void> save(List<Debt> next) async {
    await widget.store.setDebts(next);
    if (!mounted) return;
    setState(() => debts = next);
  }

  Future<void> edit(Debt? existing) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final principal = TextEditingController(
      text: existing == null ? '' : fmt(existing.principalCents),
    );
    final rate = TextEditingController(
      text: existing == null
          ? ''
          : (existing.annualBps / 100).toStringAsFixed(2),
    );
    final payment = TextEditingController(
      text: existing == null ? '' : fmt(existing.paymentCents),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t(existing == null ? 'add_debt' : 'edit_debt')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('debtName'),
                controller: name,
                decoration: InputDecoration(labelText: s.t('debt_name')),
              ),
              TextField(
                key: const ValueKey('debtPrincipal'),
                controller: principal,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.t('debt_principal'),
                  hintText: '0.00',
                ),
              ),
              TextField(
                key: const ValueKey('debtRate'),
                controller: rate,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.t('debt_rate'),
                  hintText: '12.00',
                ),
              ),
              TextField(
                key: const ValueKey('debtPayment'),
                controller: payment,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.t('debt_payment'),
                  hintText: '0.00',
                ),
              ),
            ],
          ),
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
    );
    if (saved != true || !mounted) return;
    int principalCents;
    int paymentCents;
    int bps;
    try {
      principalCents = parseMoney(principal.text);
      paymentCents = parseMoney(payment.text);
      bps = parsePercent(rate.text);
    } catch (_) {
      return;
    }
    final label = name.text.trim();
    if (label.isEmpty || principalCents <= 0 || paymentCents <= 0) return;
    final debt = Debt(
      id: existing?.id ?? 'debt${clock.now().microsecondsSinceEpoch}',
      name: label,
      principalCents: principalCents,
      annualBps: bps,
      paymentCents: paymentCents,
    );
    final next = existing == null
        ? [...debts, debt]
        : [
            for (final d in debts)
              if (d.id == existing.id) debt else d,
          ];
    await save(next);
  }

  Future<void> delete(Debt debt) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(debt.name),
        content: Text(s.t('delete_debt')),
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
    if (yes != true) return;
    await save([
      for (final d in debts)
        if (d.id != debt.id) d,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('debts_title'))),
      body: SafeArea(
        child: FillListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(s.t('debts_intro'), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            if (debts.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(s.t('no_debts')),
                ),
              )
            else
              CardGrid(
                minItemWidth: 380,
                children: [
                  for (final debt in debts)
                    Card(
                      key: ValueKey('debt-${debt.id}'),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    debt.name,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                // A tablet has room for the words, and a word
                                // beside the icon needs its own line: squeezed
                                // into this row it took the width the debt
                                // name needs.
                                if (!isTabletWidth(context)) ...[
                                  RowAction(
                                    icon: Icons.edit_outlined,
                                    label: s.t('edit_debt'),
                                    onPressed: () => edit(debt),
                                  ),
                                  RowAction(
                                    icon: Icons.delete_outline,
                                    label: s.t('delete_debt'),
                                    onPressed: () => delete(debt),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              s.f('debt_owed', {
                                'amount': fmt(debt.principalCents),
                              }),
                            ),
                            Text(
                              s.f('debt_rate_line', {
                                // money() takes hundredths, and basis points are
                                // hundredths of a percent: 1200 reads 12.00 with
                                // the separator this locale writes.
                                'rate': s.money(debt.annualBps),
                                'payment': fmt(debt.paymentCents),
                              }),
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 6),
                            ..._verdict(theme, debt),
                            if (isTabletWidth(context))
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    RowAction(
                                      icon: Icons.edit_outlined,
                                      label: s.t('edit_debt'),
                                      onPressed: () => edit(debt),
                                    ),
                                    RowAction(
                                      icon: Icons.delete_outline,
                                      label: s.t('delete_debt'),
                                      onPressed: () => delete(debt),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => edit(null),
              icon: const Icon(Icons.add),
              label: Text(s.t('add_debt')),
            ),
            const SizedBox(height: 20),
            _planCard(theme),
          ],
        ),
      ),
    );
  }

  /// Snowball against avalanche, Pro. The basic debt list above stays
  /// free; only the multi-debt plan is gated.
  Widget _planCard(ThemeData theme) {
    return ValueListenableBuilder<bool>(
      valueListenable: Billing.isPro,
      builder: (context, pro, _) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('debt_plan_title'), style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(s.t('debt_plan_intro'), style: theme.textTheme.bodyLarge),
                const SizedBox(height: 12),
                if (!pro) ...[
                  Text(
                    s.t('debt_plan_locked'),
                    key: const ValueKey('debt-plan-locked'),
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const ValueKey('debt-plan-open-pro'),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              PaywallPage(store: widget.store, s: s),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                    child: Text(s.t('lesson_open_pro')),
                  ),
                ] else if (debts.length < 2)
                  Text(
                    s.t('debt_plan_need_two'),
                    style: theme.textTheme.bodyLarge,
                  )
                else ...[
                  _planLine(theme, DebtStrategy.snowball, 'debt_snowball'),
                  const SizedBox(height: 10),
                  _planLine(theme, DebtStrategy.avalanche, 'debt_avalanche'),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _planLine(ThemeData theme, DebtStrategy strategy, String labelKey) {
    final plan = debtPlan(debts, strategy: strategy, extraCents: extraCents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.t(labelKey), style: theme.textTheme.titleMedium),
        Text(
          plan.neverClears
              ? s.f('debt_never_clears', {
                  'interest': fmt(
                    debts.fold(
                      0,
                      (sum, d) =>
                          sum + monthlyInterest(d.principalCents, d.annualBps),
                    ),
                  ),
                })
              : s.f('debt_plan_line', {
                  'months': monthsLine(plan.months),
                  'interest': fmt(plan.interestCents),
                }),
          key: ValueKey('debt-plan-${strategy.name}'),
          style: theme.textTheme.bodyLarge,
        ),
      ],
    );
  }

  List<Widget> _verdict(ThemeData theme, Debt debt) {
    final plan = payoff(debt);
    if (plan.neverClears) {
      return [
        Text(
          s.f('debt_never_clears', {
            'interest': fmt(
              monthlyInterest(debt.principalCents, debt.annualBps),
            ),
          }),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
      ];
    }
    return [
      Text(
        s.f('debt_payoff', {
          'months': monthsLine(plan.months),
          'interest': fmt(plan.interestCents),
        }),
        style: theme.textTheme.bodyMedium,
      ),
    ];
  }
}
