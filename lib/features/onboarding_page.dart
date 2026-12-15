import 'package:material_ui/material_ui.dart';

import '../core/strings.dart';

/// First-run introduction. Shown once, before the home screen; the paywall
/// is offered once after this, never during it.
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({super.key, required this.s, required this.onDone});
  final S s;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 20),
              Text(
                s.t('onboarding_title'),
                key: const ValueKey('onboarding-title'),
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),
              Text(s.t('onboarding_body'), style: theme.textTheme.bodyLarge),
              const SizedBox(height: 12),
              Text(s.t('onboarding_free'), style: theme.textTheme.bodyMedium),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('onboarding-start'),
                  onPressed: onDone,
                  child: Text(s.t('onboarding_start')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
