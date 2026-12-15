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

  /// The Banner unit of each record. Only the Banner placement is used.
  static const String androidBannerUnitId =
      'ca-app-pub-1953373847953177/5675269865';
  static const String iosBannerUnitId = 'ca-app-pub-1953373847953177/8907937863';

  /// Ads are non-personalised on iOS, always: no tracking permission is asked
  /// for and no advertising identifier is used, so the app needs no prompt and
  /// no tracking declaration.
  static bool nonPersonalized = false;

  static bool get isIos => defaultTargetPlatform == TargetPlatform.iOS;

  static String get appId => isIos ? iosAppId : androidAppId;

  static String get bannerUnitId =>
      isIos ? iosBannerUnitId : androidBannerUnitId;

  /// Rewarded / interstitial / app-open units. No real unit ids for these
  /// placements exist in this repo yet, and Google's test ids must never
  /// ship, so they stay empty: the rewarded unlock reports itself
  /// unavailable and the lesson stays locked until real ids are wired in
  /// from the app's AdMob record. Do not fill these with test ids.
  static const String androidRewardedUnitId = '';
  static const String iosRewardedUnitId = '';
  static const String androidInterstitialUnitId = '';
  static const String iosInterstitialUnitId = '';
  static const String androidAppOpenUnitId = '';
  static const String iosAppOpenUnitId = '';

  static String get rewardedUnitId =>
      isIos ? iosRewardedUnitId : androidRewardedUnitId;

  static bool get isRewardedConfigured =>
      !captureMode && isReal(rewardedUnitId);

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
      _shape.hasMatch(id) && !id.startsWith(testPublisher);
}
