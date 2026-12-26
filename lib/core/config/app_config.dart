import 'package:material_ui/material_ui.dart' show Color;

/// Central app configuration (RoidNet standard). Single source for app-wide
/// values: identity, links, contact and theme seed.
class AppConfig {
  AppConfig._();

  static const String appNameEn = 'Budget Planner';
  static const String appNameAr = 'مخطط الميزانية';

  // Standard RoidNet settings/contact config (skills: roidnet-standards)
  static const String packageName = 'com.roidnet.budgetplanner';
  static String get packageSuffix =>
      packageName.replaceFirst('com.roidnet.', '');
  static const bool isReligiousApp = false;
  // Deep teal-green: this app's own identity (daily money, calm), not a
  // shared fleet colour.
  static const Color seed = Color(0xFF0B6E4F);
  static const String defaultLocale = 'en';

  /// The currency a person sees before they pick one.
  ///
  /// Currency is the person's own setting and is stored with their data. It is
  /// deliberately not derived from the interface language: an Arabic speaker
  /// in Turkey budgets in lira, and a language switch must never relabel the
  /// money already on the screen.
  static const String defaultCurrency = 'USD';
  static const String feedbackCollection = 'feedback';
  static String get privacyPolicyUrl =>
      'https://roidnet.com/links/app-privacy.html?utm_source=$packageSuffix';
  static String get termsOfUseUrl =>
      'https://roidnet.com/links/app-terms.html?utm_source=$packageSuffix';
  static String get iqraUrl =>
      'https://roidnet.com/links/iqra.html?utm_source=$packageSuffix';
  static String get ourAppsUrl =>
      'https://roidnet.com/links/apps.html?utm_source=$packageSuffix';
  static String get whatsappChannelUrl =>
      'https://roidnet.com/l/wa-channel/?utm_source=$packageSuffix';
  static const String roidnetUrl = 'https://roidnet.com/';
  static const String supportEmail = 'info@roidnet.com';
  static const String developerName = 'RoidNet';
  static const String whatsappNumber = '+963933025098';
  static String getWhatsappUrl(String languageCode) {
    final isArabic = languageCode == 'ar';
    final appName = isArabic ? appNameAr : appNameEn;
    final message = isArabic
        ? 'السلام عليكم، أرغب بتطوير تطبيقات مخصصة لعملي، وأريد الاستفسار عن الخدمات والأسعار ومدة التنفيذ. أنا قادم من تطبيق ($appName).'
        : 'Hello, I would like to develop custom apps for my business. Please tell me about your services, prices and timeline. I am coming from the ($appName) app.';
    return 'https://wa.me/${whatsappNumber.replaceAll('+', '').replaceAll(' ', '')}?text=${Uri.encodeComponent(message)}';
  }

  static String get playStoreUrl =>
      'https://play.google.com/store/apps/details?id=$packageName';

  /// Where a subscriber manages or cancels: the store that sold the
  /// subscription, one tap from Settings and the paywall. Cancelling
  /// must never be a hunt (the competitors' most-hated failure).
  static const String playSubscriptionsUrl =
      'https://play.google.com/store/account/subscriptions';
  static const String appStoreSubscriptionsUrl =
      'https://apps.apple.com/account/subscriptions';
}
