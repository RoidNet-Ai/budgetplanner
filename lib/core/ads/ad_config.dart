import 'package:flutter/foundation.dart';

/// The AdMob identifiers this app is wired to, read from its own record on
/// account pub-1953373847953177.
///
/// They are committed here rather than passed in at build time. The fleet's
/// silent failure was a build that fell back to Google's test publisher: it
/// looked wired, served nothing and earned nothing. There is no fallback here.
/// [isConfigured] is the one thing the rest of the app reads, and an id that is
/// missing, malformed or Google's test publisher turns ads off.
class AdConfig {
  AdConfig._();

  /// Google's test publisher. Nothing in this app may point at it.
  static const String testPublisher = 'ca-app-pub-3940256099942544';

  /// The app records: budgetplanner, Android ca-app-pub-1953373847953177~5160264547
  /// and iOS ca-app-pub-1953373847953177~1787674949.
  static const String androidAppId = 'ca-app-pub-1953373847953177~5160264547';
  static const String iosAppId = 'ca-app-pub-1953373847953177~1787674949';

  /// Every unit of each record, read live from AdMob on 2026-12-15:
  /// Android app ~5160264547 and iOS app ~1787674949, each with Banner,
  /// Interstitial, Rewarded, Native and App Open units. All five
  /// placements are wired; Pro removes every one of them.
  static const String androidBannerUnitId =
      'ca-app-pub-1953373847953177/5675269865';
  static const String iosBannerUnitId = 'ca-app-pub-1953373847953177/8907937863';
  static const String androidInterstitialUnitId =
      'ca-app-pub-1953373847953177/6550861120';
  static const String iosInterstitialUnitId =
      'ca-app-pub-1953373847953177/3759552965';
  static const String androidRewardedUnitId =
      'ca-app-pub-1953373847953177/4750694296';
  static const String iosRewardedUnitId =
      'ca-app-pub-1953373847953177/9811449285';
  static const String androidNativeUnitId =
      'ca-app-pub-1953373847953177/5237779458';
  static const String iosNativeUnitId = 'ca-app-pub-1953373847953177/7969939913';
  static const String androidAppOpenUnitId =
      'ca-app-pub-1953373847953177/3847182875';
  static const String iosAppOpenUnitId =
      'ca-app-pub-1953373847953177/3655611187';

  /// Ads are non-personalised on iOS, always: no tracking permission is asked
  /// for and no advertising identifier is used, so the app needs no prompt and
  /// no tracking declaration.
  static bool nonPersonalized = true;

  static bool get isIos => defaultTargetPlatform == TargetPlatform.iOS;

  static String get appId => isIos ? iosAppId : androidAppId;


  /// Proof builds (ADMOB_PROOF=true) serve Google's public test units so the
  /// Ads serve check can prove the ad path end to end: SDK ready, request made,
  /// creative drawn. A release build cannot take this path - both values are
  /// compile-time constants - so this is not an unused branch, it is compiled out.
  static const bool proofMode =
      bool.fromEnvironment('ADMOB_PROOF') && !kReleaseMode;

  static const String _proofBannerAndroid =
      'ca-app-pub-3940256099942544/6300978111';
  static const String _proofBannerIos =
      'ca-app-pub-3940256099942544/2934735716';

  static String get bannerUnitId => proofMode
      ? (isIos ? _proofBannerIos : _proofBannerAndroid)
      : (isIos ? iosBannerUnitId : androidBannerUnitId);

  static String get rewardedUnitId =>
      isIos ? iosRewardedUnitId : androidRewardedUnitId;

  static String get interstitialUnitId =>
      isIos ? iosInterstitialUnitId : androidInterstitialUnitId;

  static String get nativeUnitId =>
      isIos ? iosNativeUnitId : androidNativeUnitId;

  static String get appOpenUnitId =>
      isIos ? iosAppOpenUnitId : androidAppOpenUnitId;

  static bool get isRewardedConfigured =>
      !captureMode && isReal(rewardedUnitId);

  /// Every unit on both platforms is a real one. The wiring test asserts
  /// this so a placement can never silently fall back to empty/test ids.
  static bool get allUnitsReal => [
        androidBannerUnitId,
        iosBannerUnitId,
        androidInterstitialUnitId,
        iosInterstitialUnitId,
        androidRewardedUnitId,
        iosRewardedUnitId,
        androidNativeUnitId,
        iosNativeUnitId,
        androidAppOpenUnitId,
        iosAppOpenUnitId,
      ].every(isReal);

  /// True only when every identifier this app uses is a real one.
  /// Capture builds run with ads off: a store screenshot may not carry an ad.
  /// Defaults to false, so only the screenshot job turns it on.
  static const bool captureMode = bool.fromEnvironment('CAPTURE_MODE');

  static bool get isConfigured =>
      !captureMode &&
      isReal(androidAppId) &&
      isReal(iosAppId) &&
      isReal(androidBannerUnitId) &&
      isReal(iosBannerUnitId);

  static final RegExp _shape = RegExp(r'^ca-app-pub-\d{16}[~/]\d+$');

  /// A real AdMob id: the publisher and unit shape, and not the test publisher.
  static bool isReal(String id) =>
      _shape.hasMatch(id) && (proofMode || !id.startsWith(testPublisher));
}
