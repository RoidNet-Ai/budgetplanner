import 'package:material_ui/material_ui.dart';

import '../core/billing.dart';
import '../core/store.dart';
import '../core/strings.dart';

import '../core/widgets/roidnet_settings_section.dart';
import 'paywall_page.dart';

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
        ValueListenableBuilder<bool>(
          valueListenable: Billing.isPro,
          builder: (context, pro, _) => ListTile(
            key: const ValueKey('settings-pro'),
            leading: const Icon(Icons.workspace_premium_outlined),
            title: Text(s.t('pro_open')),
            subtitle: pro ? Text(s.t('pro_active')) : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => PaywallPage(store: store, s: s),
              ),
            ),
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
