/// Central app configuration (RoidNet standard).
class AppConfig {
  AppConfig._();

  static const String appNameEn = 'Budget Planner';
  static const String appNameAr = 'Budget Planner';

  // Standard RoidNet settings/contact config (skills: roidnet-standards)
  static const String packageName = 'com.roidnet.budgetplanner';
  static String get packageSuffix =>
      packageName.replaceFirst('com.roidnet.', '');
  static const bool isReligiousApp = false;
  static const String feedbackCollection = 'feedback';
  static String get privacyPolicyUrl =>
      'https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html?utm_source=$packageSuffix';
  static String get termsOfUseUrl =>
      'https://roidnet-ai.github.io/roidnet-dashboard/legal/app-terms.html?utm_source=$packageSuffix';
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
  static const String contactPhone = '+963 933 025 098';
  static String getWhatsappUrl(String languageCode) {
    final isArabic = languageCode == 'ar';
    final appName = isArabic ? appNameAr : appNameEn;
    final message = isArabic
        ? 'السلام عليكم، أنا قادم من تطبيق ($appName) وأرغب في الاستفسار عن خدمات تطوير التطبيقات مخصصة.'
        : 'Hello, I am coming from ($appName) app and I want to inquire about custom app development services.';
    return 'https://wa.me/${whatsappNumber.replaceAll('+', '').replaceAll(' ', '')}?text=${Uri.encodeComponent(message)}';
  }

  static String get playStoreUrl =>
      'https://play.google.com/store/apps/details?id=$packageName';
}
