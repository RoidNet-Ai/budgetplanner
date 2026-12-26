import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/ads/ads_init.dart';
import 'core/ads/full_screen_ads.dart';
import 'core/billing.dart';
import 'core/capture_seed.dart';
import 'core/config/app_config.dart';
import 'core/store.dart';
import 'core/strings.dart';
import 'features/home_page.dart';
import 'features/onboarding_page.dart';
import 'features/paywall_page.dart';

/// Capture builds only: hide the system bars so the store frames show the app
/// and nothing else.
///
/// Two gates, on purpose. The flag is off unless the build passes
/// --dart-define=STORE_IMMERSIVE=true, and the call is inside a kReleaseMode
/// check as well, so a release build behaves like this code is not here even if
/// the flag is set: a shipped app that hides the status bar is a defect nobody
/// notices until a review.
///
/// Why the app and not the emulator: `settings put global policy_control
/// immersive.full=*` still reads back exactly as written on Android 13+, and it
/// no longer drives the bars. The capture lane set it, confirmed it, relaunched
/// the app, and every frame still carried the taskbar and the navigation
/// buttons. Immersive is a request the app makes of its own window.
const bool _storeImmersive = bool.fromEnvironment('STORE_IMMERSIVE');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_storeImmersive && !kReleaseMode) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  // Capture builds only: an ordinary month, so no frame opens on zeros.
  await seedCaptureHistory(await SharedPreferences.getInstance());
  final store = await Store.open();
  // Consent and the ads SDK run beside the first frame, never in front of it.
  // start() does not throw: a build that cannot initialise ads runs with them
  // off instead of taking the app down.
  unawaited(AdsInit.start());
  // Interstitial/app-open preload beside the first frame too; both are
  // frequency-capped, Pro removes them, and neither shows on cold launch.
  FullScreenAds.instance.start();
  // Billing beside the first frame too. start() never throws and the gate
  // is fail-closed until a real entitlement says otherwise.
  unawaited(Billing.start(store));
  runApp(BudgetPlanner(store: store, firstRunFlow: true));
}

class BudgetPlanner extends StatefulWidget {
  const BudgetPlanner({
    super.key,
    required this.store,
    this.themeOverride,
    this.firstRunFlow = false,
  });
  final Store store;

  /// Run onboarding (once) and then offer the paywall (once). Only the
  /// real entry point enables it; frame tests render the home screen
  /// directly, as they always have.
  final bool firstRunFlow;

  /// A theme to draw with instead of the app's own. It exists for the local
  /// frame tests, which have to load a font stack by hand: the frames render
  /// the real root, so the font has to arrive through it rather than around it.
  final ThemeData? themeOverride;

  @override
  State<BudgetPlanner> createState() => _BudgetPlannerState();
}

class _BudgetPlannerState extends State<BudgetPlanner> {
  Store get store => widget.store;
  bool _onboardingDone = false;
  bool _paywallOffered = false;
  final _navigatorKey = GlobalKey<NavigatorState>();

  bool get _showOnboarding =>
      widget.firstRunFlow && !store.onboardingSeen && !_onboardingDone;

  Future<void> _finishOnboarding() async {
    await store.setOnboardingSeen();
    if (!mounted) return;
    setState(() => _onboardingDone = true);
    // The paywall is offered once, after onboarding, never during it and
    // never to a subscriber. Closing it (X or Continue) shows the
    // one-time welcome offer immediately; closing that goes home. A
    // purchase or restore at either step skips the rest. Both flags are
    // set before showing, so the pair can never repeat.
    if (!store.paywallShown && !Billing.isPro.value && !_paywallOffered) {
      _paywallOffered = true;
      await store.setPaywallShown();
      if (!mounted) return;
      final bought = await _navigatorKey.currentState?.push<bool>(
        MaterialPageRoute(
          builder: (_) => PaywallPage(store: store, s: S(store.locale)),
        ),
      );
      if (!mounted || bought == true || Billing.isPro.value) return;
      if (store.welcomePaywallShown) return;
      await store.setWelcomePaywallShown();
      if (!mounted) return;
      await _navigatorKey.currentState?.push<bool>(
        MaterialPageRoute(
          builder: (_) =>
              PaywallPage(store: store, s: S(store.locale), welcome: true),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: store.localeChanges,
    builder: (context, _, _) {
      final s = S(store.locale);
      return MaterialApp(
        navigatorKey: _navigatorKey,
        debugShowCheckedModeBanner: false,
        theme:
            widget.themeOverride ??
            ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(seedColor: AppConfig.seed),
              textTheme: _textTheme,
              filledButtonTheme: FilledButtonThemeData(
                style: _buttonStyle(s.rtl ? 'Almarai' : 'Noto Sans'),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: _buttonStyle(s.rtl ? 'Almarai' : 'Noto Sans'),
              ),
              // The app draws with a face it carries, not with whatever the
              // device falls back to: a system face that lacks a glyph the app's
              // own copy emits shows the reader a box. Arabic in the Arabic
              // face, Latin in the Latin face, each with the other behind it,
              // so the fleet does not render its Latin two ways.
              fontFamily: s.rtl ? 'Almarai' : 'Noto Sans',
              fontFamilyFallback: const ['Almarai', 'Noto Sans'],
            ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppConfig.seed,
            brightness: Brightness.dark,
          ),
          textTheme: _textTheme,
          filledButtonTheme: FilledButtonThemeData(
                style: _buttonStyle(s.rtl ? 'Almarai' : 'Noto Sans'),
              ),
          outlinedButtonTheme: OutlinedButtonThemeData(
                style: _buttonStyle(s.rtl ? 'Almarai' : 'Noto Sans'),
              ),
          fontFamily: s.rtl ? 'Almarai' : 'Noto Sans',
          fontFamilyFallback: const ['Almarai', 'Noto Sans'],
        ),
        // The app states the languages it carries. Without this it never says
        // what it is in, so nothing can check that the language it promises is
        // the one it delivers, and a device set to a language we do not carry
        // gets whatever the default happens to be.
        supportedLocales: const [Locale('en'), Locale('ar')],
        locale: Locale(s.code),
        // The framework's own strings, in the language the app is in: the date
        // picker, the text selection menu and the rest.
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // One direction for the whole app, above the Navigator. A wrapper
        // inside a screen only covers that screen: every pushed page and every
        // dialog renders above it and would fall back to left to right.
        builder: (context, child) => Directionality(
          textDirection: s.rtl ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
        home: _showOnboarding
            ? OnboardingPage(s: s, onDone: _finishOnboarding, store: store)
            : HomePage(store: store),
      );
    },
  );
}

/// One central type scale for the whole app: large, bold, readable at a
/// glance in English and Arabic. Screens pick from this scale instead of
/// shrinking text to fit more on a page.
const _textTheme = TextTheme(
  displaySmall: TextStyle(fontSize: 40, fontWeight: FontWeight.w800),
  headlineMedium: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
  headlineSmall: TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
  titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
  titleMedium: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
  titleSmall: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
  bodyLarge: TextStyle(fontSize: 18, height: 1.45),
  bodyMedium: TextStyle(fontSize: 16, height: 1.45),
  bodySmall: TextStyle(fontSize: 14, height: 1.4),
  labelLarge: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
);

/// A button's label is the app's text, so it carries the app's face.
///
/// ButtonStyle.textStyle replaces the theme's label style instead of merging
/// into it, and a TextStyle with no family leaves the label in the engine
/// default: boxes in a capture, and the system face on a device. The theme's
/// own fontFamily never reached these buttons.
ButtonStyle _buttonStyle(String family) => ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 58)),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          fontFamily: family,
          fontFamilyFallback: const ['Almarai', 'Noto Sans'],
        ),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      ),
    );
