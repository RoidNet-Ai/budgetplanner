import 'package:material_ui/material_ui.dart';

import '../core/layout.dart';

import '../core/budget_math.dart';
import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'add_expense.dart';
import 'date_label.dart';
import 'package:clock/clock.dart';

enum ExpenseSort { newest, oldest, biggest, smallest }

/// Pure filter/sort for the expenses list, kept apart from the widget so
/// tests can prove search, category filter and every sort order.
List<Entry> filterExpenses(
  List<Entry> entries, {
  required List<Category> categories,
  required String locale,
  String query = '',
  String? categoryId,
  ExpenseSort sort = ExpenseSort.newest,
}) {
  String nameOf(String id) {
    for (final c in categories) {
      if (c.id == id) return c.name(locale);
    }
    return id;
  }

  final q = query.trim().toLowerCase();
  final out = [
    for (final e in entries)
      if ((categoryId == null || e.categoryId == categoryId) &&
          (q.isEmpty ||
              nameOf(e.categoryId).toLowerCase().contains(q) ||
              '${e.cents / 100}'.contains(q) ||
              '${e.cents}'.contains(q)))
        e,
  ];
  out.sort((a, b) {
    switch (sort) {
      case ExpenseSort.newest:
        return b.date.compareTo(a.date);
      case ExpenseSort.oldest:
        return a.date.compareTo(b.date);
      case ExpenseSort.biggest:
        return b.cents.compareTo(a.cents);
      case ExpenseSort.smallest:
        return a.cents.compareTo(b.cents);
    }
  });
  return out;
}

/// Every expense, editable and deletable. The person's data is never
/// locked behind Pro: search, filter, sort, edit and delete are free.
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;
  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  String query = '';
  String? categoryId;
  ExpenseSort sort = ExpenseSort.newest;

  S get s => widget.s;
  Store get store => widget.store;

  String categoryName(String id) {
    for (final c in store.categories) {
      if (c.id == id) return c.name(s.code);
    }
    return id;
  }

  Future<void> _add() async {
    final result = await showAddExpense(
      context,
      s: s,
      categories: store.categories,
      date: clock.now(),
    );
    if (result == null || !mounted) return;
    final now = clock.now();
    await store.setEntries([
      ...store.entries,
      Entry(
        id: 'e${now.microsecondsSinceEpoch}',
        categoryId: result.categoryId,
        cents: result.cents,
        date: DateTime(now.year, now.month, now.day),
      ),
    ]);
    if (mounted) setState(() {});
  }

  Future<void> _edit(Entry entry) async {
    final amount = TextEditingController(text: s.money(entry.cents));
    var picked = entry.categoryId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(s.t('edit_expense')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  key: const ValueKey('expense-edit-amount'),
                  controller: amount,
                  autofocus: true,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: Theme.of(context).textTheme.headlineSmall,
                  decoration: InputDecoration(
                    labelText: s.t('amount'),
                    hintText: '0.00',
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  s.t('category'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in store.categories)
                      ChoiceChip(
                        key: ValueKey('expense-edit-category-${c.id}'),
                        label: Text(c.name(s.code)),
                        selected: picked == c.id,
                        onSelected: (_) => setLocal(() => picked = c.id),
                      ),
                  ],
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
              key: const ValueKey('expense-edit-save'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    int cents;
    try {
      cents = parseMoney(amount.text);
    } on ArgumentError {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
      return;
    }
    if (cents <= 0) return;
    await store.setEntries([
      for (final e in store.entries)
        e.id == entry.id ? e.copyWith(cents: cents, categoryId: picked) : e,
    ]);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s.t('expense_updated'))));
  }

  Future<void> _delete(Entry entry) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '${categoryName(entry.categoryId)} · ${s.money(entry.cents)}',
        ),
        content: Text(s.t('delete_expense')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const ValueKey('expense-delete-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('delete')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await store.setEntries([
      for (final e in store.entries)
        if (e.id != entry.id) e,
    ]);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s.t('expense_deleted'))));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = filterExpenses(
      store.entries,
      categories: store.categories,
      locale: s.code,
      query: query,
      categoryId: categoryId,
      sort: sort,
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('expenses_title'))),
      body: SafeArea(
        child: FillListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(s.t('expenses_intro'), style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('expenses-search'),
              onChanged: (v) => setState(() => query = v),
              decoration: InputDecoration(
                labelText: s.t('expenses_search'),
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(s.t('expenses_all')),
                  selected: categoryId == null,
                  onSelected: (_) => setState(() => categoryId = null),
                ),
                for (final c in store.categories)
                  ChoiceChip(
                    key: ValueKey('expenses-filter-${c.id}'),
                    label: Text(c.name(s.code)),
                    selected: categoryId == c.id,
                    onSelected: (_) => setState(() => categoryId = c.id),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, key) in [
                  (ExpenseSort.newest, 'sort_newest'),
                  (ExpenseSort.oldest, 'sort_oldest'),
                  (ExpenseSort.biggest, 'sort_biggest'),
                  (ExpenseSort.smallest, 'sort_smallest'),
                ])
                  ChoiceChip(
                    key: ValueKey('expenses-$key'),
                    label: Text(s.t(key)),
                    selected: sort == value,
                    onSelected: (_) => setState(() => sort = value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (shown.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    s.t('expenses_empty'),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              )
            else
              for (final e in shown)
                Card(
                  child: ListTile(
                    key: ValueKey('expense-${e.id}'),
                    title: Text(
                      categoryName(e.categoryId),
                      style: theme.textTheme.titleMedium,
                    ),
                    subtitle: Text(dateLabel(s, e.date)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            s.money(e.cents),
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          key: ValueKey('expense-edit-${e.id}'),
                          tooltip: s.t('edit'),
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(e),
                        ),
                        IconButton(
                          key: ValueKey('expense-delete-${e.id}'),
                          tooltip: s.t('delete'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(e),
                        ),
                      ],
                    ),
                    onTap: () => _edit(e),
                  ),
                ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('expenses-add'),
                onPressed: _add,
                icon: const Icon(Icons.add),
                label: Text(s.t('add_expense')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
