import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'ad_config.dart';
import 'ads_init.dart';

/// The app's banner, at the bottom of the main screen.
///
/// It collapses to nothing until an ad has actually loaded, so a build with
/// ads off, no consent, no fill or no network leaves no empty box behind. Only
/// the Banner placement is used.
class BannerAdBar extends StatefulWidget {
  const BannerAdBar({super.key});

  @override
  State<BannerAdBar> createState() => _BannerAdBarState();
}

class _BannerAdBarState extends State<BannerAdBar> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    AdsInit.adsReady.addListener(_onReadyChanged);
    if (AdsInit.adsReady.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  void _onReadyChanged() {
    if (AdsInit.adsReady.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  Future<void> _load() async {
    if (_requested || !mounted || kIsWeb) return;
    _requested = true;
    final width = MediaQuery.of(context).size.width.truncate();
    final AdSize? size = await AdSize.getLargeAnchoredAdaptiveBannerAdSizeWithOrientation(
      MediaQuery.of(context).orientation,
      width,
    );
    if (!mounted) return;
    // A null size used to return here and say nothing, which is another way an
    // ad can go missing with no failure anywhere. Fall back to a standard
    // banner and say so.
    var chosen = size;
    if (chosen == null) {
      debugPrint('${AdsInit.logTag}: banner size unavailable, using 320x50');
      chosen = AdSize.banner;
    }
    final ad = BannerAd(
      adUnitId: AdConfig.bannerUnitId,
      size: chosen,
      request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          debugPrint('${AdsInit.logTag}: banner loaded ${_ad?.size.width}x${_ad?.size.height}');
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('${AdsInit.logTag}: banner ${error.code} ${error.message}');
          ad.dispose();
        },
      ),
    );
    _ad = ad;
    debugPrint('${AdsInit.logTag}: banner requesting ${AdConfig.bannerUnitId}');
    await ad.load();
  }

  @override
  void dispose() {
    AdsInit.adsReady.removeListener(_onReadyChanged);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
