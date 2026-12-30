import 'package:material_ui/material_ui.dart';

import '../core/budget_math.dart';
import '../core/period.dart';
import '../core/strings.dart';
import 'date_label.dart';

/// Add an expense in two simple steps: amount, then category, then save.
/// One step per sheet page, one big primary action per step.
///
/// Returns the amount in cents and the category id, or null when closed.
Future<({int cents, String categoryId})?> showAddExpense(
  BuildContext context, {
  required S s,
  required List<Category> categories,
  required DateTime date,
}) {
  if (categories.isEmpty) return Future.value(null);
  return showModalBottomSheet<({int cents, String categoryId})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        _AddExpenseSheet(s: s, categories: categories, date: date),
  );
}

class _AddExpenseSheet extends StatefulWidget {
  const _AddExpenseSheet({
    required this.s,
    required this.categories,
    required this.date,
  });
  final S s;
  final List<Category> categories;
  final DateTime date;

  @override
  State<_AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<_AddExpenseSheet> {
  final _amount = TextEditingController();
  int _step = 0;
  String? _error;

  S get s => widget.s;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _cents {
    try {
      final v = parseMoney(_amount.text);
      return v > 0 ? v : null;
    } on ArgumentError {
      return null;
    }
  }

  void _next() {
    if (_cents == null) {
      setState(() => _error = s.t('two_decimals'));
      return;
    }
    setState(() {
      _error = null;
      _step = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Back on the category step returns to the amount step; on the
    // first step it closes the sheet normally.
    final sheet = SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          8,
          24,
          24 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _step == 0 ? _amountStep(theme) : _categoryStep(theme),
      ),
    );
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _step > 0) setState(() => _step = 0);
      },
      child: sheet,
    );
  }

  Widget _amountStep(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('add_expense'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          s.f('recorded_on', {'date': dateLabel(s, widget.date)}),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        Text(s.t('add_expense_amount'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('add-expense-amount'),
          controller: _amount,
          autofocus: true,
          textDirection: TextDirection.ltr,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: theme.textTheme.headlineMedium,
          decoration: InputDecoration(
            hintText: '0.00',
            border: const OutlineInputBorder(),
            errorText: _error,
          ),
          onSubmitted: (_) => _next(),
        ),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('add-expense-next'),
          onPressed: _next,
          child: Text(s.t('next_step')),
        ),
      ],
    );
  }

  Widget _categoryStep(ThemeData theme) {
    final cents = _cents ?? 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('add_expense_category'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          s.money(cents),
          key: const ValueKey('add-expense-amount-echo'),
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final c in widget.categories)
                Card(
                  child: ListTile(
                    key: ValueKey('add-expense-category-${c.id}'),
                    title: Text(
                      c.name(s.code),
                      style: theme.textTheme.titleMedium,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(
                      context,
                    ).pop((cents: cents, categoryId: c.id)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const ValueKey('add-expense-back'),
          onPressed: () => setState(() => _step = 0),
          child: Text(s.t('back_step')),
        ),
      ],
    );
  }
}
