/// RevenueCat / in-app purchase configuration (RoidNet standard).
///
/// Product IDs must match identically across Google Play, the App Store and
/// RevenueCat, all mapped to the [entitlementId] entitlement. The public SDK
/// keys are injected at build time (`--dart-define=REVENUECAT_ANDROID_KEY=...`
/// / `REVENUECAT_IOS_KEY=...`) from CI secrets; they are not committed. An
/// empty key means billing is not configured yet: the app then runs with the
/// free tier open and paid content locked (fail-closed), never the reverse.
class IAPConfig {
  IAPConfig._();

  static const String revenueCatApiKeyAndroid = String.fromEnvironment(
    'REVENUECAT_ANDROID_KEY',
  );
  static const String revenueCatApiKeyIos = String.fromEnvironment(
    'REVENUECAT_IOS_KEY',
  );
  static const String entitlementId = 'pro';

  static const String weeklyId = 'budgetplanner_weekly';
  static const String monthlyId = 'budgetplanner_monthly';
  static const String yearlyId = 'budgetplanner_yearly';
  static const String lifetimeId = 'budgetplanner_lifetime';

  static const List<String> productIds = [
    weeklyId,
    monthlyId,
    yearlyId,
    lifetimeId,
  ];

  static const String premiumStatusKey = 'is_premium';
}
