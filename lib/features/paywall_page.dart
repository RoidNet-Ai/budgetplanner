import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart' hide Store;
import 'package:url_launcher/url_launcher.dart';

import '../core/billing.dart';
import '../core/config/app_config.dart';
import '../core/config/iap_config.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'learn_tab.dart' show lessonCount;

/// The Pro paywall. Dismissible always; prices come only from the store
/// packages RevenueCat returns, never from constants in this file. When
/// billing is not configured yet it says plans are unavailable instead of
/// showing invented prices, and the free app keeps working behind it.
///
/// With [welcome] true this is the one-time welcome offer shown right
/// after the first paywall is closed: the welcome offering's products
/// (weekly/monthly plus the discounted yearly/lifetime), never the
/// regular yearly or lifetime under a discount title.
class PaywallPage extends StatefulWidget {
  const PaywallPage({
    super.key,
    required this.store,
    required this.s,
    this.welcome = false,
  });
  final Store store;
  final S s;
  final bool welcome;

  @override
  State<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends State<PaywallPage> {
  List<Package> packages = const [];
  bool loading = true;
  bool busy = false;

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    Billing.packages(
      offeringId: widget.welcome
          ? IAPConfig.welcomeOfferingId
          : IAPConfig.defaultOfferingId,
    ).then((value) {
      if (mounted) {
        setState(() {
          packages = value;
          loading = false;
        });
      }
    });
  }

  /// A plan name in the app's language, from the product id. The store
  /// title is the fallback for an id this build does not know.
  String planName(Package package) {
    final id = package.storeProduct.identifier;
    if (id.startsWith(IAPConfig.yearlyDiscountId)) {
      return s.t('plan_yearly_welcome');
    }
    if (id.startsWith(IAPConfig.lifetimeDiscountId)) {
      return s.t('plan_lifetime_welcome');
    }
    if (id.startsWith(IAPConfig.weeklyId)) return s.t('plan_weekly');
    if (id.startsWith(IAPConfig.monthlyId)) return s.t('plan_monthly');
    if (id.startsWith(IAPConfig.yearlyId)) return s.t('plan_yearly');
    if (id.startsWith(IAPConfig.lifetimeId)) return s.t('plan_lifetime');
    return package.storeProduct.title;
  }

  /// The full price's period and renewal, in plain words under every
  /// plan: a subscription says it renews, lifetime says it never does.
  /// No countdown anywhere on this screen; the welcome prices are real
  /// store products, not a timer.
  String planPeriod(Package package) {
    final id = package.storeProduct.identifier;
    if (id.startsWith(IAPConfig.lifetimeDiscountId) ||
        id.startsWith(IAPConfig.lifetimeId)) {
      return s.t('plan_period_lifetime');
    }
    if (id.startsWith(IAPConfig.weeklyId)) return s.t('plan_period_weekly');
    if (id.startsWith(IAPConfig.monthlyId)) {
      return s.t('plan_period_monthly');
    }
    return s.t('plan_period_yearly');
  }

  Future<void> _manageSubscription() async {
    final url = defaultTargetPlatform == TargetPlatform.iOS
        ? AppConfig.appStoreSubscriptionsUrl
        : AppConfig.playSubscriptionsUrl;
    await _open(url);
  }

  Future<void> _buy(Package package) async {
    setState(() => busy = true);
    final ok = await Billing.purchase(widget.store, package);
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('paywall_failed'))));
    }
  }

  Future<void> _restore() async {
    setState(() => busy = true);
    final ok = await Billing.restore(widget.store);
    if (!mounted) return;
    setState(() => busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.t(ok ? 'paywall_restored' : 'paywall_none'))),
    );
    if (ok) Navigator.of(context).pop(true);
  }

  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // A link that cannot open must not take the paywall down with it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.t(widget.welcome ? 'paywall_welcome_title' : 'paywall_title'),
          key: ValueKey(
            widget.welcome ? 'paywall-welcome-title' : 'paywall-title',
          ),
        ),
        leading: IconButton(
          key: const ValueKey('paywall-close'),
          icon: const Icon(Icons.close),
          tooltip: s.t('paywall_close'),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              s.t(widget.welcome ? 'paywall_welcome_body' : 'paywall_body'),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            for (final benefit in [
              s.t('paywall_benefit_goals'),
              s.t('paywall_benefit_forecast'),
              s.f('paywall_benefit_lessons', {'total': lessonCount}),
              s.t('paywall_benefit_ads'),
              s.t('paywall_benefit_core'),
            ])
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(benefit, style: theme.textTheme.bodyLarge),
                dense: true,
              ),
            const SizedBox(height: 16),
            if (loading)
              const Center(child: CircularProgressIndicator())
            else if (packages.isEmpty)
              Text(
                s.t('paywall_unavailable'),
                key: const ValueKey('paywall-unavailable'),
                style: theme.textTheme.bodyLarge,
              )
            else
              for (final package in packages)
                Card(
                  child: ListTile(
                    key: ValueKey(
                      'paywall-plan-${package.storeProduct.identifier}',
                    ),
                    title: Text(
                      planName(package),
                      style: theme.textTheme.titleMedium,
                    ),
                    subtitle: Text(
                      '${package.storeProduct.description}\n${planPeriod(package)}',
                    ),
                    trailing: Text(
                      package.storeProduct.priceString,
                      style: theme.textTheme.titleLarge,
                    ),
                    onTap: busy ? null : () => _buy(package),
                  ),
                ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('paywall-continue-free'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(s.t('paywall_close')),
            ),
            TextButton(
              key: const ValueKey('paywall-restore'),
              onPressed: busy ? null : _restore,
              child: Text(s.t('paywall_restore')),
            ),
            TextButton(
              key: const ValueKey('paywall-manage-subscription'),
              onPressed: _manageSubscription,
              child: Text(s.t('manage_subscription')),
            ),
            const SizedBox(height: 8),
            Text(
              s.t('subscription_terms'),
              key: const ValueKey('paywall-subscription-terms'),
              style: theme.textTheme.bodyMedium,
            ),
            const Divider(height: 32),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _open(AppConfig.termsOfUseUrl),
                  child: Text(s.t('paywall_terms')),
                ),
                TextButton(
                  onPressed: () => _open(AppConfig.privacyPolicyUrl),
                  child: Text(s.t('paywall_privacy')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              AppConfig.contactPhone,
              textDirection: TextDirection.ltr,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
