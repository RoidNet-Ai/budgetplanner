import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart' hide Store;
import 'package:url_launcher/url_launcher.dart';

import '../core/billing.dart';
import '../core/config/app_config.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'learn_tab.dart' show lessonCount;

/// The Pro paywall. Dismissible always; prices come only from the store
/// packages RevenueCat returns, never from constants in this file. When
/// billing is not configured yet it says plans are unavailable instead of
/// showing invented prices, and the free app keeps working behind it.
class PaywallPage extends StatefulWidget {
  const PaywallPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;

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
    Billing.packages().then((value) {
      if (mounted) {
        setState(() {
          packages = value;
          loading = false;
        });
      }
    });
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
        title: Text(s.t('paywall_title')),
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
            Text(s.t('paywall_body'), style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            for (final benefit in [
              s.f('paywall_benefit_lessons', {'total': lessonCount}),
              s.t('paywall_benefit_ads'),
              s.t('paywall_benefit_core'),
            ])
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(benefit),
                dense: true,
              ),
            const SizedBox(height: 16),
            if (loading)
              const Center(child: CircularProgressIndicator())
            else if (packages.isEmpty)
              Text(
                s.t('paywall_unavailable'),
                key: const ValueKey('paywall-unavailable'),
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final package in packages)
                Card(
                  child: ListTile(
                    title: Text(package.storeProduct.title),
                    subtitle: Text(package.storeProduct.description),
                    trailing: Text(
                      package.storeProduct.priceString,
                      style: theme.textTheme.titleMedium,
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
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
