import 'package:material_ui/material_ui.dart';

import 'core/config.dart';
import 'core/store.dart';
import 'core/strings.dart';
import 'features/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(BudgetPlanner(store: await Store.open()));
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
            ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppConfig.seed,
            brightness: Brightness.dark,
          ),
        ),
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
