import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../core/layout.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/billing.dart';
import '../core/budget_math.dart';
import '../core/config/app_config.dart';
import '../core/store.dart';
import '../core/strings.dart';

import '../core/widgets/roidnet_settings_section.dart';
import 'categories_page.dart';
import 'expenses_page.dart';
import 'paywall_page.dart';
import 'package:clock/clock.dart';

/// Settings: language, currency, Pro, backup/restore and the store's
/// subscription page. Backup and restore are free, always: the budget
/// lives on this phone, so one file the person owns is the honest
/// answer to a lost phone (competitors lock export behind Premium or
/// lose the data in a sync failure). A Pro user sees no upgrade offer
/// here, only the active state and how to manage the subscription.
class SettingsTab extends StatelessWidget {
  const SettingsTab({
    super.key,
    required this.store,
    required this.s,
    required this.onChanged,
  });
  final Store store;
  final S s;
  final VoidCallback onChanged;

  Future<void> _exportBackup() async {
    final json = jsonEncode(store.exportBackup());
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(json),
            name: 'budgetplanner-backup.json',
            mimeType: 'application/json',
          ),
        ],
        subject: s.t('backup_title'),
      ),
    );
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked == null || !context.mounted) return;
    Map<String, Object?>? backup;
    try {
      final bytes = await picked.readAsBytes();
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map) backup = Map<String, Object?>.from(decoded);
    } catch (_) {
      backup = null;
    }
    if (!context.mounted) return;
    if (backup == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('backup_failed'))));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('backup_restore_confirm_title')),
        content: Text(s.t('backup_restore_confirm_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const ValueKey('backup-restore-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('backup_restore')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final ok = await store.importBackup(backup);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.t(ok ? 'backup_restored' : 'backup_failed'))),
    );
    if (ok) onChanged();
  }


  Future<void> _editIncome(BuildContext context) async {
    final controller = TextEditingController(
      text: store.expectedIncomeCents == 0
          ? ''
          : s.money(store.expectedIncomeCents),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('income_edit')),
        content: TextField(
          key: const ValueKey('income-field'),
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.ltr,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: Theme.of(context).textTheme.headlineSmall,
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
            key: const ValueKey('income-save'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = controller.text.trim().isEmpty
          ? 0
          : parseMoney(controller.text);
      await store.setExpectedIncomeCents(cents);
    } on ArgumentError {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('two_decimals'))));
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s.t('income_saved'))));
    onChanged();
  }

  /// Reset with a backup first and an explicit confirmation. If the
  /// backup share is dismissed, nothing is cleared.
  Future<void> _reset(BuildContext context, {required bool all}) async {
    final first = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t(all ? 'reset_all' : 'reset_period')),
        content: Text(s.t(all ? 'reset_all_body' : 'reset_period_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const ValueKey('reset-backup-first'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('reset_backup_first')),
          ),
        ],
      ),
    );
    if (first != true || !context.mounted) return;
    final json = jsonEncode(store.exportBackup());
    ShareResult result;
    try {
      result = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(json),
              name: 'budgetplanner-backup.json',
              mimeType: 'application/json',
            ),
          ],
          subject: s.t('backup_title'),
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.t('reset_cancelled'))));
      }
      return;
    }
    if (!context.mounted) return;
    if (result.status == ShareResultStatus.dismissed) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('reset_cancelled'))));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t(all ? 'reset_all' : 'reset_period')),
        content: Text(s.t(all ? 'reset_all_body' : 'reset_period_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const ValueKey('reset-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.t('reset_confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    if (all) {
      await store.resetAllData();
    } else {
      final now = clock.now();
      final start = store.frame.startOf(now);
      await store.resetPeriod(start, store.frame.next(start));
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s.t('reset_done'))));
    onChanged();
  }

  Future<void> _whatsapp() async {
    try {
      await launchUrl(
        Uri.parse(AppConfig.getWhatsappUrl(s.code)),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // WhatsApp not installed must not take Settings down.
    }
  }

  Future<void> _manageSubscription() async {
    final url = defaultTargetPlatform == TargetPlatform.iOS
        ? AppConfig.appStoreSubscriptionsUrl
        : AppConfig.playSubscriptionsUrl;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // A store page that cannot open must not take Settings down.
    }
  }

  Future<void> _restorePurchases(BuildContext context) async {
    final ok = await Billing.restore(store);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.t(ok ? 'paywall_restored' : 'paywall_none'))),
    );
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FillListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(s.t('language'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final l in kLocales)
              ChoiceChip(
                label: Text(localeNames[l]!),
                selected: store.locale == l,
                onSelected: (_) async {
                  await store.setLocale(l);
                  onChanged();
                },
              ),
          ],
        ),
        const Divider(height: 32),
        Text(s.t('currency_label'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in const [
              'USD',
              'EUR',
              'SAR',
              'AED',
              'QAR',
              'KWD',
              'EGP',
              'IQD',
              'JOD',
              'TRY',
              'GBP',
            ])
              ChoiceChip(
                label: Text(c),
                selected: store.currency == c,
                onSelected: (_) async {
                  await store.setCurrency(c);
                  onChanged();
                },
              ),
          ],
        ),
        const Divider(height: 32),
        Text(s.t('backup_title'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(s.t('backup_body'), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('settings-backup-export'),
          onPressed: _exportBackup,
          icon: const Icon(Icons.download_outlined),
          label: Text(s.t('backup_export')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('settings-backup-restore'),
          onPressed: () => _restoreBackup(context),
          icon: const Icon(Icons.upload_outlined),
          label: Text(s.t('backup_restore')),
        ),

        const Divider(height: 32),
        Text(s.t('income_title'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(s.t('income_body'), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('settings-income-edit'),
          onPressed: () => _editIncome(context),
          icon: const Icon(Icons.payments_outlined),
          label: Text(
            store.expectedIncomeCents == 0
                ? s.t('income_edit')
                : '${s.t('income_edit')}: ${s.money(store.expectedIncomeCents)}',
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('settings-expenses-open'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ExpensesPage(store: store, s: s),
            ),
          ),
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text(s.t('expenses_open')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('settings-categories-open'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CategoriesPage(store: store, s: s),
            ),
          ),
          icon: const Icon(Icons.category_outlined),
          label: Text(s.t('categories_open')),
        ),
        const Divider(height: 32),
        Text(s.t('reset_title'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(s.t('reset_body'), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('settings-reset-period'),
          onPressed: () => _reset(context, all: false),
          icon: const Icon(Icons.restart_alt_outlined),
          label: Text(s.t('reset_period')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('settings-reset-all'),
          onPressed: () => _reset(context, all: true),
          icon: const Icon(Icons.delete_forever_outlined),
          label: Text(s.t('reset_all')),
        ),
        const Divider(height: 32),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const ValueKey('settings-whatsapp'),
            onPressed: _whatsapp,
            icon: const Icon(Icons.chat_outlined),
            label: Text(s.t('contact_whatsapp')),
          ),
        ),
        const Divider(height: 32),
        ValueListenableBuilder<bool>(
          valueListenable: Billing.isPro,
          builder: (context, pro, _) => ListTile(
            key: const ValueKey('settings-pro'),
            leading: const Icon(Icons.workspace_premium_outlined),
            title: Text(s.t('pro_open')),
            subtitle: pro ? Text(s.t('pro_active')) : null,
            // No upgrade offer to a Pro user: the tile only opens the
            // paywall while there is something to buy.
            trailing: pro ? null : const Icon(Icons.chevron_right),
            onTap: pro
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PaywallPage(store: store, s: s),
                    ),
                  ),
          ),
        ),
        ListTile(
          key: const ValueKey('settings-manage-subscription'),
          leading: const Icon(Icons.subscriptions_outlined),
          title: Text(s.t('manage_subscription')),
          trailing: const Icon(Icons.open_in_new),
          onTap: _manageSubscription,
        ),
        ListTile(
          key: const ValueKey('settings-restore-purchases'),
          leading: const Icon(Icons.restore_outlined),
          title: Text(s.t('paywall_restore')),
          onTap: () => _restorePurchases(context),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            s.t('subscription_terms'),
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const Divider(height: 32),
        Text(s.t('disclaimer')),
        const Divider(height: 32),
        Text(s.t('privacy'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(s.t('privacy_note')),
        const SizedBox(height: 12),
        RoidnetSettingsSection(skip: {}),
      ],
    );
  }
}
