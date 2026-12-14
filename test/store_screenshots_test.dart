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
    loader.addFont(
      Future.value(ByteData.sublistView(File(p).readAsBytesSync())),
    );
  }
  await loader.load();
}

void main() {
  testWidgets(
    'store screenshots',
    skip: Platform.environment['STORE_SHOTS'] == null,
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final sdk =
          Platform.environment['FLUTTER_ROOT'] ??
          '${Platform.environment['HOME']}/flutter';
      await _font('MaterialIcons', [
        '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);
      await _font('Roboto', [
        '/home/sandbox/fonts/NotoSansMerged-Regular.ttf',
        '/home/sandbox/fonts/NotoSansMerged-Bold.ttf',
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
      // The amount inputs live on the calculator tab, and the app opens on the
      // period tab: without this tap the finders below match nothing and the run
      // dies with "Bad state: No element".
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
      await tester.tap(find.byIcon(Icons.menu_book));
      await settle();
      await shoot();
      await tester.tap(find.byIcon(Icons.settings));
      await settle();
      await tester.tap(find.text('العربية'));
      await settle();
      lang = 'ar';
      n = 0;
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
