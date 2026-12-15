import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../billing.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// The native placement, as one card inside the lesson list at the
/// free/locked boundary. It collapses to nothing until an ad has
/// actually loaded, so ads off, no consent, no fill or no network leaves
/// no empty box, and Pro removes it like every other placement. The
/// medium template is Google's built-in layout, clearly labelled as an
/// ad by the SDK itself.
class NativeAdCard extends StatefulWidget {
  const NativeAdCard({super.key});

  @override
  State<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends State<NativeAdCard> {
  NativeAd? _ad;
  bool _loaded = false;
  bool _requested = false;

  Future<void> _load() async {
    if (_requested || !mounted || kIsWeb) return;
    _requested = true;
    try {
      final ad = NativeAd(
        adUnitId: AdConfig.nativeUnitId,
        request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
        nativeTemplateStyle: NativeTemplateStyle(
          templateType: TemplateType.medium,
          mainBackgroundColor: Theme.of(context).colorScheme.surface,
          cornerRadius: 12,
        ),
        listener: NativeAdListener(
          onAdLoaded: (_) {
            debugPrint('${AdsInit.logTag}: native loaded');
            if (mounted) setState(() => _loaded = true);
          },
          onAdFailedToLoad: (ad, error) {
            debugPrint(
              '${AdsInit.logTag}: native ${error.code} ${error.message}',
            );
            ad.dispose();
          },
        ),
      );
      _ad = ad;
      debugPrint('${AdsInit.logTag}: native requesting');
      await ad.load();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: native load threw $e');
    }
  }

  void _onProChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    AdsInit.whenReady().then((_) {
      if (mounted && !Billing.isPro.value) _load();
    });
    Billing.isPro.addListener(_onProChanged);
  }

  @override
  void dispose() {
    Billing.isPro.removeListener(_onProChanged);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Billing.isPro.value) return const SizedBox.shrink();
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(height: 320, child: AdWidget(ad: ad)),
    );
  }
}
