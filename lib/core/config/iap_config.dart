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

  /// Welcome-offer products: the same Pro entitlement at welcome prices
  /// (yearly $14.99, lifetime $29.99 in the US base price), shown once
  /// after the first paywall is closed. Separate store products, so the
  /// regular prices are never touched.
  static const String yearlyDiscountId = 'budgetplanner_yearly_discount';
  static const String lifetimeDiscountId = 'budgetplanner_lifetime_discount';

  static const String defaultOfferingId = 'default';
  static const String welcomeOfferingId = 'welcome';

  /// The regular paywall: weekly, monthly, yearly, lifetime.
  static const List<String> productIds = [
    weeklyId,
    monthlyId,
    yearlyId,
    lifetimeId,
  ];

  /// The welcome paywall: weekly and monthly at their regular prices,
  /// yearly and lifetime at the welcome prices. The regular yearly and
  /// lifetime are deliberately absent, so the offer is real.
  static const List<String> welcomeProductIds = [
    weeklyId,
    monthlyId,
    yearlyDiscountId,
    lifetimeDiscountId,
  ];

  /// Product ids for one RevenueCat offering lookup key.
  static List<String> productIdsFor(String offeringId) =>
      offeringId == welcomeOfferingId ? welcomeProductIds : productIds;

  static const String premiumStatusKey = 'is_premium';
}
