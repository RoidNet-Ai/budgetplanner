import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/billing.dart';
import '../core/config/app_config.dart';
import '../core/store.dart';
import '../core/strings.dart';

import '../core/widgets/roidnet_settings_section.dart';
import 'paywall_page.dart';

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
    return ListView(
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
