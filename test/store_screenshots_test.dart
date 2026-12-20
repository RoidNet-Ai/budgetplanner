// Store screenshots. Run locally with:
//   STORE_SHOTS=1 flutter test test/store_screenshots_test.dart
// Output: build/store_shots/<lang>/<n>.png at 1290x2796. Not part of CI.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/main.dart';
import 'package:budgetplanner/core/store.dart';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final file = File(p);
    if (!file.existsSync()) {
      throw StateError('$family font not found at $p');
    }
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  testWidgets(
    'store screenshots',
    skip: Platform.environment['STORE_SHOTS'] == null,
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      // Every face comes from the SDK that is running the test or from this
      // repo's own assets. The Latin faces used to be read out of
      // /home/sandbox/fonts, which exists on one machine: anywhere else the
      // capture died on a FileSystemException before the first frame.
      final sdk = Platform.environment['FLUTTER_ROOT'];
      if (sdk == null || sdk.isEmpty) {
        throw StateError('FLUTTER_ROOT is not set: the capture needs the SDK fonts');
      }
      await _font('MaterialIcons', [
        '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);
      // The theme names only Almarai (RTL) and Noto Sans (LTR). Roboto is
      // registered against the app's own Noto so text drawn outside the theme
      // still has real glyphs rather than the test engine's boxes.
      await _font('Roboto', ['assets/fonts/NotoSans-Regular.ttf']);
      await _font('Noto Sans', ['assets/fonts/NotoSans-Regular.ttf']);
      await _font('Almarai', [
        'assets/fonts/Almarai-Regular.ttf',
        'assets/fonts/Almarai-Bold.ttf',
      ]);

      tester.view.physicalSize = const Size(1290, 2796);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final store = await Store.open();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: BudgetPlanner(store: store),
        ),
      );

      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
      }

      var n = 0;
      var lang = 'en';
      Future<void> shoot() async {
        n++;
        await settle();
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 3);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/store_shots/$lang/$n.png')
            ..createSync(recursive: true);
          file.writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      await tester.pump(const Duration(seconds: 1));
      await settle();
      await shoot();
      await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
      await settle();
      await shoot();
      // Distinct third state: moving 5 points to savings changes the amounts.
      await tester.drag(find.byType(ListView).first, const Offset(0, 2400));
      await settle();
      // The calculator is a section on the Today page now, below the fold, not
      // a tab of its own. The icon only exists once the list has been scrolled
      // to it, so scroll first or this tap finds nothing.
      await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
      await settle();
      await tester.tap(find.byIcon(Icons.calculate_outlined));
      await settle();
      await tester.enterText(find.byKey(const ValueKey('input2')), '35');
      await tester.enterText(find.byKey(const ValueKey('input3')), '15');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.tap(find.text('Monthly income split'));
      await settle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
      await settle();
      await shoot();
      // The calculator opens as a pushed page with no bottom navigation, so go
      // back to the Today page before tapping a destination.
      await tester.pageBack();
      await settle();
      await tester.tap(find.byIcon(Icons.menu_book));
      await settle();
      await shoot();
      await tester.tap(find.byIcon(Icons.settings));
      await settle();
      await tester.tap(find.text('العربية'));
      await settle();
      lang = 'ar';
      n = 0;
      // Back to the Today page before reaching for the calculator section again.
      await tester.tap(find.byIcon(Icons.today_outlined));
      await settle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
      await settle();
      await tester.tap(find.byIcon(Icons.calculate_outlined));
      await settle();
      await shoot();
      await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
      await settle();
      if (tester.any(find.byIcon(Icons.menu_book))) {
        await tester.tap(find.byIcon(Icons.menu_book));
        await settle();
      }
      await shoot();
    },
  );
}
