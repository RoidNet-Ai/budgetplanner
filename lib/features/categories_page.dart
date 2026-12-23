import 'package:material_ui/material_ui.dart';

import '../core/layout.dart';

import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'package:clock/clock.dart';

/// Groups (categories): add, rename, delete. Deleting a group moves its
/// expenses to another group, so no expense is ever lost by a rename or
/// a delete. Free, always.
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;
  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  S get s => widget.s;
  Store get store => widget.store;

  Future<String?> _nameDialog(String title, String initial) async {
    final controller = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const ValueKey('category-name-field'),
          controller: controller,
          autofocus: true,
          style: Theme.of(context).textTheme.titleLarge,
          decoration: InputDecoration(labelText: s.t('category_name')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const ValueKey('category-name-save'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (ok != true) return null;
    final name = controller.text.trim();
    return name.isEmpty ? null : name;
  }

  Future<void> _add() async {
    final name = await _nameDialog(s.t('category_add'), '');
    if (name == null || !mounted) return;
    await store.setCategories([
      ...store.categories,
      Category(
        id: 'c${clock.now().microsecondsSinceEpoch}',
        nameEn: name,
        nameAr: name,
        plannedCents: 0,
      ),
    ]);
    if (mounted) setState(() {});
  }

  Future<void> _rename(Category category) async {
    final name = await _nameDialog(
      s.t('category_rename'),
      category.name(s.code),
    );
    if (name == null || !mounted) return;
    await store.setCategories([
      for (final c in store.categories)
        c.id == category.id
            ? c.copyWith(
                nameEn: s.code == 'ar' ? c.nameEn : name,
                nameAr: s.code == 'ar' ? name : c.nameAr,
              )
            : c,
    ]);
    if (mounted) setState(() {});
  }

  Future<void> _delete(Category category) async {
    if (store.categories.length <= 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('category_last'))));
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(category.name(s.code)),
        content: Text(s.t('category_delete')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const ValueKey('category-delete-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('delete')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final remaining = [
      for (final c in store.categories)
        if (c.id != category.id) c,
    ];
    // Expenses and bills in the deleted group move to the first
    // remaining group. Nothing the person recorded disappears.
    final fallback = remaining.first.id;
    await store.setEntries([
      for (final e in store.entries)
        e.categoryId == category.id ? e.copyWith(categoryId: fallback) : e,
    ]);
    await store.setBills([
      for (final b in store.bills)
        b.categoryId == category.id
            ? Bill(
                id: b.id,
                nameEn: b.nameEn,
                nameAr: b.nameAr,
                categoryId: fallback,
                cents: b.cents,
                dayOfMonth: b.dayOfMonth,
              )
            : b,
    ]);
    await store.setCategories(remaining);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('categories_title'))),
      body: SafeArea(
        child: FillListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(s.t('categories_intro'), style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            for (final c in store.categories)
              Card(
                child: ListTile(
                  key: ValueKey('category-${c.id}'),
                  title: Text(
                    c.name(s.code),
                    style: theme.textTheme.titleMedium,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: ValueKey('category-rename-${c.id}'),
                        tooltip: s.t('edit'),
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _rename(c),
                      ),
                      IconButton(
                        key: ValueKey('category-delete-${c.id}'),
                        tooltip: s.t('delete'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(c),
                      ),
                    ],
                  ),
                  onTap: () => _rename(c),
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('category-add'),
                onPressed: _add,
                icon: const Icon(Icons.add),
                label: Text(s.t('category_add')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
