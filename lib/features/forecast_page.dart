import 'package:material_ui/material_ui.dart';

import '../core/layout.dart';

import '../core/billing.dart';
import '../core/budget_math.dart';
import '../core/insights.dart';
import '../core/paydays.dart';
import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'date_label.dart';
import 'paywall_page.dart';
import 'package:clock/clock.dart';

/// Pro cash-flow forecast: from the unpaid bills and the next payday,
/// will the money last, and if not, when does it run short? An estimate
/// from the person's own figures, labelled as one; no accuracy promise.
class ForecastPage extends StatefulWidget {
  const ForecastPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;

  @override
  State<ForecastPage> createState() => _ForecastPageState();
}

class _ForecastPageState extends State<ForecastPage> {
  S get s => widget.s;

  CashflowForecast _forecast() {
    final store = widget.store;
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    final period = buildPeriod(
      categories: store.categories,
      entries: store.entries,
      paydayDay: store.paydayDay,
      anyDay: now,
      plans: store.plans,
      frame: store.frame,
    );
    // Bills by real date from today to 40 days out, unpaid in their period.
    final bills = <ForecastBill>[];
    for (final gap in billsBetween(
      today,
      addDays(today, 40),
      store.bills,
    )) {
      final periodStart = store.frame.startOf(gap.due);
      if (store.isBillPaid(periodStart, gap.bill.id)) continue;
      bills.add(
        ForecastBill(
          name: gap.bill.name(s.code),
          cents: gap.bill.cents,
          due: gap.due,
        ),
      );
    }
    final schedule = store.paySchedule;
    var nextPayday = schedule.nextOnOrAfter(addDays(today, 1));
    if (!nextPayday.isAfter(today)) {
      nextPayday = schedule.nextOnOrAfter(addDays(today, 2));
    }
    return forecastCashflow(
      availableCents: period.availableCents,
      bills: bills,
      today: today,
      nextPayday: nextPayday,
      expectedIncomeCents: store.expectedIncomeCents,
    );
  }

  Future<void> _editIncome() async {
    final controller = TextEditingController(
      text: widget.store.expectedIncomeCents == 0
          ? ''
          : s.money(widget.store.expectedIncomeCents),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('forecast_income')),
        content: TextField(
          key: const ValueKey('forecastIncome'),
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.ltr,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: '0.00'),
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
    if (ok != true || !mounted) return;
    try {
      final cents = controller.text.trim().isEmpty
          ? 0
          : parseMoney(controller.text);
      await widget.store.setExpectedIncomeCents(cents);
      if (mounted) setState(() {});
    } on ArgumentError {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('forecast_title'))),
      body: SafeArea(
        child: ValueListenableBuilder<bool>(
          valueListenable: Billing.isPro,
          builder: (context, pro, _) {
            if (!pro) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.lock_outline, size: 56),
                    const SizedBox(height: 16),
                    Text(
                      s.t('forecast_locked'),
                      key: const ValueKey('forecast-locked'),
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.t('forecast_intro'),
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const ValueKey('forecast-open-pro'),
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
                  ],
                ),
              );
            }
            final f = _forecast();
            return FillListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text(s.t('forecast_intro'), style: theme.textTheme.bodyLarge),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.enoughUntilPayday
                              ? s.t('forecast_enough')
                              : s.f('forecast_short', {
                                  'amount': s.money(f.shortfallCents),
                                  'date': f.shortfallDate == null
                                      ? dateLabel(s, f.nextPayday)
                                      : dateLabel(s, f.shortfallDate!),
                                }),
                          key: const ValueKey('forecast-verdict'),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: f.enoughUntilPayday
                                ? null
                                : theme.colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _row(
                          theme,
                          s.t('left_period_short'),
                          s.money(f.availableCents),
                        ),
                        _row(
                          theme,
                          s.t('forecast_due'),
                          s.money(f.dueBeforePaydayCents),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.f('forecast_payday', {
                            'date': dateLabel(s, f.nextPayday),
                          }),
                          style: theme.textTheme.bodyLarge,
                        ),
                        if (widget.store.expectedIncomeCents > 0) ...[
                          const SizedBox(height: 8),
                          Text(
                            s.f('forecast_after', {
                              'amount': s.money(f.afterPaydayCents),
                            }),
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const ValueKey('forecast-edit-income'),
                  onPressed: _editIncome,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(s.t('forecast_income')),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _row(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(value, style: theme.textTheme.titleLarge),
          ),
        ],
      ),
    );
  }
}
