import 'package:material_ui/material_ui.dart';

import '../core/double_back_exit.dart';
import '../core/period.dart' show clampPayday;
import '../core/store.dart';
import '../core/strings.dart';

/// First-run introduction, one step per page: the value, then payday and
/// currency (skippable), then ready. Shown once, before the home screen;
/// the paywall is offered once after this, never during it. No branding
/// on these screens: the app speaks for itself.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.s, required this.onDone, this.store});
  final S s;
  final VoidCallback onDone;

  /// Where payday/currency choices are saved. Optional so frame tests can
  /// render the page alone.
  final Store? store;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int _step = 0;
  final _pressAgainToExit = PressAgainToExit();

  /// Back in this wizard steps back one page and never exits; on the
  /// first step it follows the root rule (notice, then exit on a second
  /// press within 2 seconds).
  void _onBackPressed() {
    if (_step > 0) {
      _pressAgainToExit.reset();
      setState(() => _step -= 1);
      return;
    }
    _pressAgainToExit.handle(context, s);
  }

  int _payday = 1;
  String _currency = 'USD';

  static const _currencies = [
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
  ];

  S get s => widget.s;

  Future<void> _saveChoices() async {
    final store = widget.store;
    if (store == null) return;
    await store.setPaydayDay(clampPayday(_payday));
    await store.setCurrency(_currency);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaffold = Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: Container(
                        height: 6,
                        margin: EdgeInsetsDirectional.only(end: i < 2 ? 8 : 0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: i <= _step
                              ? theme.colorScheme.primary
                              : theme.colorScheme.surfaceContainerHighest,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              // Scrollable, so a small phone or large system font can
              // never push the primary action off the screen.
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_step == 0) ..._valueStep(theme),
                      if (_step == 1) ..._paydayStep(theme),
                      if (_step == 2) ..._readyStep(theme),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_step == 0)
                FilledButton(
                  key: const ValueKey('onboarding-next'),
                  onPressed: () => setState(() => _step = 1),
                  child: Text(s.t('next_step')),
                ),
              if (_step == 1) ...[
                FilledButton(
                  key: const ValueKey('onboarding-next'),
                  onPressed: () async {
                    await _saveChoices();
                    if (mounted) setState(() => _step = 2);
                  },
                  child: Text(s.t('next_step')),
                ),
                TextButton(
                  key: const ValueKey('onboarding-skip'),
                  onPressed: () => setState(() => _step = 2),
                  child: Text(s.t('onb_skip')),
                ),
              ],
              if (_step == 2)
                FilledButton(
                  key: const ValueKey('onboarding-start'),
                  onPressed: widget.onDone,
                  child: Text(s.t('onb_start_now')),
                ),
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _onBackPressed();
      },
      child: scaffold,
    );
  }

  List<Widget> _valueStep(ThemeData theme) {
    return [
      Icon(
        Icons.account_balance_wallet_outlined,
        size: 72,
        color: theme.colorScheme.primary,
      ),
      const SizedBox(height: 24),
      Text(
        s.t('onb_step1_title'),
        key: const ValueKey('onboarding-title'),
        style: theme.textTheme.headlineMedium,
      ),
      const SizedBox(height: 12),
      Text(s.t('onb_step1_body'), style: theme.textTheme.bodyLarge),
    ];
  }

  List<Widget> _paydayStep(ThemeData theme) {
    return [
      Text(s.t('onb_step2_title'), style: theme.textTheme.headlineMedium),
      const SizedBox(height: 12),
      Text(s.t('onb_step2_body'), style: theme.textTheme.bodyLarge),
      const SizedBox(height: 24),
      Text(s.t('onb_payday'), style: theme.textTheme.titleLarge),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var day = 1; day <= 28; day++)
            ChoiceChip(
              key: ValueKey('onboarding-payday-$day'),
              label: Text(s.digits(day)),
              selected: _payday == day,
              onSelected: (_) => setState(() => _payday = day),
            ),
        ],
      ),
      const SizedBox(height: 24),
      Text(s.t('onb_currency'), style: theme.textTheme.titleLarge),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in _currencies)
            ChoiceChip(
              key: ValueKey('onboarding-currency-$c'),
              label: Text(c),
              selected: _currency == c,
              onSelected: (_) => setState(() => _currency = c),
            ),
        ],
      ),
    ];
  }

  List<Widget> _readyStep(ThemeData theme) {
    return [
      Icon(
        Icons.check_circle_outline,
        size: 72,
        color: theme.colorScheme.primary,
      ),
      const SizedBox(height: 24),
      Text(s.t('onb_step3_title'), style: theme.textTheme.headlineMedium),
      const SizedBox(height: 12),
      Text(s.t('onb_step3_body'), style: theme.textTheme.bodyLarge),
    ];
  }
}
