import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart' hide Store;

import 'ads/ad_config.dart';
import 'config/iap_config.dart';
import 'ads/ad_config.dart';
import 'store.dart';

/// Pro entitlement state, fail-closed.
///
/// The gate is `!isPro`, always. It is never conditioned on RevenueCat
/// being configured or initialising successfully: if the SDK key is
/// missing or init fails, free content stays open and paid content stays
/// locked for non-subscribers, while a cached entitlement still unlocks a
/// subscriber who is offline. (Conditioning the gate on `configured` is
/// the fleet bug that left every paid item free when billing failed.)
class Billing {
  Billing._();

  /// True only for an active (or cached) `pro` entitlement.
  static final ValueNotifier<bool> isPro = ValueNotifier<bool>(false);

  /// Whether a RevenueCat SDK key was supplied at build time.
  static bool configured = false;

  /// Last failure, for diagnostics. Never shown as a price or a promise.
  static String? lastError;

  static bool get gating => !isPro.value;

  /// Lesson gate: the free slice and rewarded unlocks are open to
  /// everyone; the rest needs Pro. Core planning is never gated.
  static bool lessonOpen({
    required int number,
    required int freeCount,
    required Set<String> rewardedLessons,
  }) =>
      isPro.value || number <= freeCount || rewardedLessons.contains('l$number');

  /// Free lessons for a section: 35% of the section, capped at 100.
  static int freeLessonCount(int total) {
    final slice = (total * 35) ~/ 100;
    return slice > 100 ? 100 : slice;
  }

  /// Start billing beside the first frame. Never throws.
  ///
  /// [keyOverride] exists for tests: an empty override simulates a build
  /// with no RevenueCat key at all, so the missing-key path stays covered
  /// now that the public SDK keys are built into [IAPConfig] and a plain
  /// [start] is always configured. Production callers never pass it.
  static Future<void> start(Store store, {String? keyOverride}) async {
    isPro.value = store.cachedPro;
    // A capture build has no store account behind it, so the store's answer is
    // "this anonymous identity owns nothing" and it would clear the entitlement
    // the capture sets, mid-session, several screens into a set. The store check
    // is skipped there for the same reason ads are: a screenshot lane must show
    // the app's screens, not the absence of a store account.
    if (AdConfig.captureMode) {
      debugPrint('Billing: capture build, store check skipped, pro=${isPro.value}');
      return;
    }
    final key =
        keyOverride ??
        (defaultTargetPlatform == TargetPlatform.iOS
            ? IAPConfig.revenueCatApiKeyIos
            : IAPConfig.revenueCatApiKeyAndroid);
    configured = key.isNotEmpty && !kIsWeb;
    if (!configured) {
      debugPrint('Billing: unconfigured (no SDK key), gate stays closed');
      return;
    }
    try {
      await Purchases.configure(PurchasesConfiguration(key));
      final info = await Purchases.getCustomerInfo();
      await _apply(store, info);
      debugPrint('Billing: ready pro=${isPro.value}');
    } catch (e) {
      // Keep the cached entitlement exactly as it was: a billing failure
      // neither grants Pro nor takes it away.
      lastError = '$e';
      debugPrint('Billing: init failed, cached pro=${isPro.value}');
    }
  }

  static Future<void> _apply(Store store, CustomerInfo info) async {
    final active =
        info.entitlements.all[IAPConfig.entitlementId]?.isActive ?? false;
    isPro.value = active;
    await store.setCachedPro(active);
  }

  /// Packages of one offering ([IAPConfig.defaultOfferingId] or
  /// [IAPConfig.welcomeOfferingId]), in product-id order, filtered to the
  /// ids that offering is allowed to sell. Empty when billing is
  /// unconfigured, the offering does not exist yet, or the store has
  /// nothing to sell; the paywall says so instead of inventing prices.
  /// The welcome offering never falls back to the current one: showing
  /// the regular yearly price under a welcome title would be a fake
  /// discount.
  static Future<List<Package>> packages({
    String offeringId = IAPConfig.defaultOfferingId,
  }) async {
    if (!configured) return const [];
    try {
      final offerings = await Purchases.getOfferings();
      final offering =
          offerings.all[offeringId] ??
          (offeringId == IAPConfig.defaultOfferingId
              ? offerings.current
              : null);
      final available = offering?.availablePackages ?? const [];
      // Play subscription identifiers arrive as subscriptionId:basePlanId
      // through RevenueCat; Apple identifiers are the plain product id.
      Package? match(String id) {
        for (final p in available) {
          final storeId = p.storeProduct.identifier;
          if (storeId == id || storeId.startsWith('$id:')) return p;
        }
        return null;
      }

      return [
        for (final id in IAPConfig.productIdsFor(offeringId))
          if (match(id) != null) match(id)!,
      ];
    } catch (e) {
      lastError = '$e';
      return const [];
    }
  }

  /// Buy [package]. Returns true when Pro is active afterwards.
  static Future<bool> purchase(Store store, Package package) async {
    if (!configured) return false;
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      await _apply(store, result.customerInfo);
      return isPro.value;
    } catch (e) {
      lastError = '$e';
      return false;
    }
  }

  /// Restore purchases (required by Apple). Returns true when Pro is
  /// active afterwards.
  static Future<bool> restore(Store store) async {
    if (!configured) return isPro.value;
    try {
      final info = await Purchases.restorePurchases();
      await _apply(store, info);
      return isPro.value;
    } catch (e) {
      lastError = '$e';
      return false;
    }
  }
}
