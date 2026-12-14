// Renders the one screen the feature graphic shows, in one language, so the
// listing art is built from this app's own UI.
//   FRAME_LANG=en STORE_FRAMES=1 flutter test test/store_frames_test.dart
// Writes store/frames/<lang>/home.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/main.dart';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  testWidgets('store frame for the feature graphic', (tester) async {
    if (Platform.environment['STORE_FRAMES'] != '1') {
      markTestSkipped('needs STORE_FRAMES=1; the frame is taken locally');
      return;
    }
    final lang = Platform.environment['FRAME_LANG'] ?? 'en';
    SharedPreferences.setMockInitialValues({'locale': lang});
    final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/tmp/sdk/flutter';
    await _font('MaterialIcons', [
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    // The family the app draws with is the platform default. Register the faces
    // for the language being captured: a Latin-only family leaves every Arabic
    // glyph as a box, and registering both at one weight makes the second one
    // replace the first rather than fall back to it.
    final faces = lang == 'ar'
        ? [
            '/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf',
            '/usr/share/fonts/truetype/noto/NotoNaskhArabic-Bold.ttf',
          ]
        : [
            '/home/sandbox/fonts/NotoSansMerged-Regular.ttf',
            '/home/sandbox/fonts/NotoSansMerged-Bold.ttf',
          ];
    await _font('Roboto', faces);
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final store = await Store.open();
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: key, child: BudgetPlanner(store: store)),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    // The course tab, not the empty first-run planner: the frame has to show
    // what the app holds rather than a screen of zeroes.
    await tester.tap(find.byIcon(Icons.menu_book));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final dir = Directory('store/frames/$lang')..createSync(recursive: true);
      File('${dir.path}/home.png').writeAsBytesSync(data.buffer.asUint8List());
      image.dispose();
    });
    // ignore: avoid_print
    print('wrote store/frames/$lang/home.png');
  });
}
