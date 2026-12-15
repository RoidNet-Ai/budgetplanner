import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/ads/ads_init.dart';
import 'core/capture_seed.dart';
import 'core/config.dart';
import 'core/store.dart';
import 'core/strings.dart';
import 'features/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Capture builds only: an ordinary month, so no frame opens on zeros.
  await seedCaptureHistory(await SharedPreferences.getInstance());
  final store = await Store.open();
  // Consent and the ads SDK run beside the first frame, never in front of it.
  // start() does not throw: a build that cannot initialise ads runs with them
  // off instead of taking the app down.
  unawaited(AdsInit.start());
  runApp(BudgetPlanner(store: store));
}

class BudgetPlanner extends StatelessWidget {
  const BudgetPlanner({super.key, required this.store, this.themeOverride});
  final Store store;

  /// A theme to draw with instead of the app's own. It exists for the local
  /// frame tests, which have to load a font stack by hand: the frames render
  /// the real root, so the font has to arrive through it rather than around it.
  final ThemeData? themeOverride;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: store.localeChanges,
    builder: (context, _, _) {
      final s = S(store.locale);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme:
            themeOverride ??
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
        home: HomePage(store: store),
      );
    },
  );
}
