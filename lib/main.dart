import 'dart:async';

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
    // never to a subscriber.
    if (!store.paywallShown && !Billing.isPro.value && !_paywallOffered) {
      _paywallOffered = true;
      await store.setPaywallShown();
      if (!mounted) return;
      await _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => PaywallPage(store: store, s: S(store.locale)),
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
            ? OnboardingPage(s: s, onDone: _finishOnboarding)
            : HomePage(store: store),
      );
    },
  );
}
