import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../billing.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// Interstitial and app-open placements, kept deliberately rare.
///
/// A budget planner is opened to check a number, so full-screen ads never
/// interrupt the core flow:
/// - Interstitial: only at a natural break, after a lesson is finished,
///   at most every third completion and never twice within three minutes.
/// - App open: only when returning from the background after at least a
///   minute away, at most once every four hours, never on cold launch,
///   and never right after another full-screen ad (returning from a
///   rewarded ad is a resume too, and stacking an app-open on it would
///   punish the user for watching).
/// Pro removes both, capture builds show neither, and every failure is a
/// log line, never a broken screen.
class FullScreenAds with WidgetsBindingObserver {
  FullScreenAds._();

  static final FullScreenAds instance = FullScreenAds._();

  InterstitialAd? _interstitial;
  AppOpenAd? _appOpen;
  bool _started = false;
  bool _showing = false;
  int _lessonCompletions = 0;
  DateTime? _lastFullScreenShown;
  DateTime? _backgroundedAt;
  DateTime? _appOpenLoadedAt;

  static const Duration _interstitialGap = Duration(minutes: 3);
  static const Duration _appOpenGap = Duration(hours: 4);
  static const Duration _minBackground = Duration(minutes: 1);
  static const Duration _appOpenExpiry = Duration(hours: 4);

  bool get _adsAllowed =>
      !kIsWeb &&
      !AdConfig.captureMode &&
      AdConfig.isConfigured &&
      AdsInit.adsReady.value &&
      !Billing.isPro.value;

  AdRequest get _request =>
      AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized);

  /// Start observing lifecycle and preload both placements once the ads
  /// SDK is ready. Safe to call once from main; never throws.
  void start() {
    if (_started || kIsWeb || AdConfig.captureMode) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    AdsInit.whenReady().then((_) {
      _loadInterstitial();
      _loadAppOpen();
    });
    Billing.isPro.addListener(() {
      if (Billing.isPro.value) {
        _interstitial?.dispose();
        _interstitial = null;
        _appOpen?.dispose();
        _appOpen = null;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _backgroundedAt == null
          ? Duration.zero
          : DateTime.now().difference(_backgroundedAt!);
      _backgroundedAt = null;
      if (away >= _minBackground) _maybeShowAppOpen();
    }
  }

  void _loadInterstitial() {
    if (!_adsAllowed || _interstitial != null) return;
    InterstitialAd.load(
      adUnitId: AdConfig.interstitialUnitId,
      request: _request,
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint('${AdsInit.logTag}: interstitial loaded');
          _interstitial = ad;
        },
        onAdFailedToLoad: (error) {
          debugPrint(
            '${AdsInit.logTag}: interstitial ${error.code} ${error.message}',
          );
          _interstitial = null;
        },
      ),
    );
  }

  void _loadAppOpen() {
    if (!_adsAllowed || _appOpen != null) return;
    AppOpenAd.load(
      adUnitId: AdConfig.appOpenUnitId,
      request: _request,
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint('${AdsInit.logTag}: app-open loaded');
          _appOpen = ad;
          _appOpenLoadedAt = DateTime.now();
        },
        onAdFailedToLoad: (error) {
          debugPrint(
            '${AdsInit.logTag}: app-open ${error.code} ${error.message}',
          );
          _appOpen = null;
        },
      ),
    );
  }

  bool get _gapPassed {
    final last = _lastFullScreenShown;
    return last == null ||
        DateTime.now().difference(last) >= _interstitialGap;
  }

  /// A lesson was finished. Shows the interstitial on every third
  /// completion when one is loaded and the gap has passed; otherwise it
  /// only counts and preloads. Returns whether an ad was shown.
  bool lessonCompleted() {
    _lessonCompletions++;
    if (!_adsAllowed || _showing) return false;
    if (_lessonCompletions % 3 != 0 || !_gapPassed) {
      _loadInterstitial();
      return false;
    }
    final ad = _interstitial;
    if (ad == null) {
      _loadInterstitial();
      return false;
    }
    _interstitial = null;
    _showInterstitial(ad);
    return true;
  }

  void _maybeShowAppOpen() {
    if (!_adsAllowed || _showing) return;
    final last = _lastFullScreenShown;
    if (last != null && DateTime.now().difference(last) < _appOpenGap) {
      return;
    }
    final ad = _appOpen;
    final loadedAt = _appOpenLoadedAt;
    if (ad == null ||
        loadedAt == null ||
        DateTime.now().difference(loadedAt) >= _appOpenExpiry) {
      ad?.dispose();
      _appOpen = null;
      _loadAppOpen();
      return;
    }
    _appOpen = null;
    _appOpenLoadedAt = null;
    _showAppOpen(ad);
  }

  void _showInterstitial(InterstitialAd ad) {
    _showing = true;
    _lastFullScreenShown = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: interstitial shown'),
      onAdDismissedFullScreenContent: (ad) {
        _showing = false;
        ad.dispose();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          '${AdsInit.logTag}: interstitial failed to show ${error.code} '
          '${error.message}',
        );
        _showing = false;
        ad.dispose();
        _loadInterstitial();
      },
    );
    unawaited(ad.show().catchError((Object e) {
      debugPrint('${AdsInit.logTag}: interstitial show threw $e');
      _showing = false;
    }));
  }

  void _showAppOpen(AppOpenAd ad) {
    _showing = true;
    _lastFullScreenShown = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: app-open shown'),
      onAdDismissedFullScreenContent: (ad) {
        _showing = false;
        ad.dispose();
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          '${AdsInit.logTag}: app-open failed to show ${error.code} '
          '${error.message}',
        );
        _showing = false;
        ad.dispose();
        _loadAppOpen();
      },
    );
    unawaited(ad.show().catchError((Object e) {
      debugPrint('${AdsInit.logTag}: app-open show threw $e');
      _showing = false;
    }));
  }

  /// A rewarded ad is about to show: stamp it so the resume that follows
  /// it can never stack an app-open ad on top.
  void noteRewardedShown() {
    _lastFullScreenShown = DateTime.now();
  }
}
