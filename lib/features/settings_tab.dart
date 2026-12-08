import 'package:material_ui/material_ui.dart';

import '../core/store.dart';
import '../core/strings.dart';

import '../core/widgets/roidnet_settings_section.dart';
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
        Text(s.t('disclaimer')),
        if (s.code == 'ar') ...[
          const SizedBox(height: 6),
          Text(s.t('ar_note'), style: theme.textTheme.bodySmall),
        ],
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
