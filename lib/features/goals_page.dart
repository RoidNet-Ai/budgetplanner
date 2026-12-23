import 'package:material_ui/material_ui.dart';

import '../core/billing.dart';
import '../core/budget_math.dart';
import '../core/daily_budget.dart';
import '../core/layout.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'paywall_page.dart';
import 'package:clock/clock.dart';

/// Savings goals. One goal is free; more are Pro. A goal that already
/// exists is never locked when Pro ends: it stays visible, editable and
/// deletable, because the person's data is not a hostage.
class GoalsPage extends StatefulWidget {
  const GoalsPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;

  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  late List<SavingsGoal> goals = widget.store.goals;
  S get s => widget.s;

  Future<void> _save(List<SavingsGoal> next) async {
    await widget.store.setGoals(next);
    if (mounted) setState(() => goals = next);
  }

  Future<void> _addGoal() async {
    if (!canAddGoal(isPro: Billing.isPro.value, existingCount: goals.length)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.t('goal_pro_locked'))));
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PaywallPage(store: widget.store, s: s),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    final name = TextEditingController();
    final target = TextEditingController();
    final saved = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('goal_add')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('goalName'),
                controller: name,
                autofocus: true,
                decoration: InputDecoration(labelText: s.t('goal_name')),
              ),
              TextField(
                key: const ValueKey('goalTarget'),
                controller: target,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.t('goal_target'),
                  hintText: '0.00',
                ),
              ),
              TextField(
                key: const ValueKey('goalSaved'),
                controller: saved,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.t('goal_saved'),
                  hintText: '0.00',
                ),
              ),
            ],
          ),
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
    int targetCents;
    int savedCents;
    try {
      targetCents = parseMoney(target.text);
      savedCents = saved.text.trim().isEmpty ? 0 : parseMoney(saved.text);
    } on ArgumentError {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
      return;
    }
    final label = name.text.trim();
    if (label.isEmpty || targetCents <= 0) return;
    await _save([
      ...goals,
      SavingsGoal(
        id: 'goal${clock.now().microsecondsSinceEpoch}',
        name: label,
        targetCents: targetCents,
        savedCents: savedCents,
      ),
    ]);
  }

  Future<void> _editGoal(SavingsGoal goal) async {
    final name = TextEditingController(text: goal.name);
    final target = TextEditingController(text: s.money(goal.targetCents));
    final saved = TextEditingController(text: s.money(goal.savedCents));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('goal_edit')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('goalEditName'),
                controller: name,
                autofocus: true,
                decoration: InputDecoration(labelText: s.t('goal_name')),
              ),
              TextField(
                key: const ValueKey('goalEditTarget'),
                controller: target,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: s.t('goal_target')),
              ),
              TextField(
                key: const ValueKey('goalEditSaved'),
                controller: saved,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: s.t('goal_saved')),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const ValueKey('goal-edit-save'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    int targetCents;
    int savedCents;
    try {
      targetCents = parseMoney(target.text);
      savedCents = saved.text.trim().isEmpty ? 0 : parseMoney(saved.text);
    } on ArgumentError {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
      return;
    }
    final label = name.text.trim();
    if (label.isEmpty || targetCents <= 0) return;
    await _save([
      for (final g in goals)
        g.id == goal.id
            ? g.copyWith(
                name: label,
                targetCents: targetCents,
                savedCents: savedCents,
              )
            : g,
    ]);
  }

  Future<void> _addMoney(SavingsGoal goal) async {
    final amount = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(goal.name),
        content: TextField(
          key: const ValueKey('goalAddAmount'),
          controller: amount,
          autofocus: true,
          textDirection: TextDirection.ltr,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: s.t('amount'),
            hintText: '0.00',
          ),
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
    int cents;
    try {
      cents = parseMoney(amount.text);
    } on ArgumentError {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
      return;
    }
    if (cents <= 0) return;
    await _save([
      for (final g in goals) g.id == goal.id ? g.addSaved(cents) : g,
    ]);
  }

  Future<void> _delete(SavingsGoal goal) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(goal.name),
        content: Text(s.t('goal_delete')),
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
    await _save([
      for (final g in goals)
        if (g.id != goal.id) g,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('goals_title'))),
      body: SafeArea(
        child: FillListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            // The upsell belongs to the person who has not bought Pro. Telling
            // a Pro user that one goal is open to them, while they look at
            // three, was wrong in the app and promotion on the frame.
            Text(
              s.t(Billing.gating ? 'goals_intro' : 'goals_intro_pro'),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            if (goals.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    s.t('no_goals'),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              )
            else
              CardGrid(
                minItemWidth: 380,
                children: [
                  for (final goal in goals)
                    Card(
                      key: ValueKey('goal-${goal.id}'),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    goal.name,
                                    style: theme.textTheme.titleLarge,
                                  ),
                                ),
                                RowAction(
                                  key: ValueKey('goal-edit-${goal.id}'),
                                  icon: Icons.edit_outlined,
                                  label: s.t('edit'),
                                  onPressed: () => _editGoal(goal),
                                ),
                                RowAction(
                                  key: ValueKey('goal-delete-${goal.id}'),
                                  icon: Icons.delete_outline,
                                  label: s.t('delete'),
                                  onPressed: () => _delete(goal),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: goal.progress,
                              minHeight: 14,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              s.f('goal_progress', {
                                'saved': s.money(goal.savedCents),
                                'target': s.money(goal.targetCents),
                                'percent': s.digits(goal.percent),
                              }),
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              goal.reached
                                  ? s.t('goal_reached')
                                  : s.f('goal_left', {
                                      'amount': s.money(goal.remainingCents),
                                    }),
                              style: theme.textTheme.bodyLarge,
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: ValueKey('goal-add-${goal.id}'),
                                onPressed: () => _addMoney(goal),
                                icon: const Icon(Icons.add),
                                label: Text(s.t('goal_add_money')),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 16),
            ValueListenableBuilder<bool>(
              valueListenable: Billing.isPro,
              builder: (context, pro, _) => SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('goal-add-new'),
                  onPressed: _addGoal,
                  icon: Icon(
                    canAddGoal(isPro: pro, existingCount: goals.length)
                        ? Icons.add
                        : Icons.lock_outline,
                  ),
                  label: Text(s.t('goal_add')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
