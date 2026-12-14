// Renders the one screen the feature graphic shows, in one language, so the
// listing art is built from this app's own UI.
//   FRAME_LANG=en STORE_FRAMES=1 flutter test test/store_frames_test.dart
// Writes store/frames/<lang>/01-period.png and 02-course.png.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/main.dart';

/// Fits the frame to the content instead of scrolling it: the period screen
/// opens on the summary card, and any scroll that lands on a card boundary
/// pushes that summary off the top. So pick the card boundary that shows the
/// most of the month, and set the capture height to end there.
///
/// The height also has to keep the composed picture inside Play's 1080x1920
/// canvas: the composer scales the frame to the full height, so a frame shorter
/// than 2293 physical pixels would come out wider than the canvas and lose its
/// sides.
Future<void> _fitToCardEdge(WidgetTester tester) async {
  final list = find.byType(ListView).first;
  final cards = find.byType(Card);
  final lines = find.byType(Text);

  List<double> cut() {
    final viewport = tester.getRect(list);
    final cuts = <double>[];
    for (var k = 0; k < lines.evaluate().length; k++) {
      final r = tester.getRect(lines.at(k));
      if (r.top < viewport.top && r.bottom > viewport.top) {
        cuts.add(r.top - viewport.top);
      } else if (r.top < viewport.bottom && r.bottom > viewport.bottom) {
        cuts.add(r.bottom - viewport.bottom);
      }
    }
    for (var k = 0; k < cards.evaluate().length; k++) {
      final r = tester.getRect(cards.at(k));
      if (r.top < viewport.bottom && r.bottom > viewport.bottom) {
        cuts.add(r.bottom - viewport.bottom);
      }
    }
    return cuts;
  }

  final listTop = tester.getRect(list).top;
  // Physical pixels converted to the logical space getRect works in.
  const minHeight = 2293.0 / 3;
  const maxHeight = 2796.0 / 3;
  final bottoms = [
    for (var k = 0; k < cards.evaluate().length; k++)
      tester.getRect(cards.at(k)).bottom - listTop,
  ].where((b) => b >= minHeight).toList()..sort();
  expect(bottoms, isNotEmpty, reason: 'no card boundary fits the canvas');
  // The tallest boundary that still fits the canvas below the app bar.
  final viewportTop = listTop;
  final target = bottoms.lastWhere(
    (b) => b <= maxHeight,
    orElse: () => bottoms.first,
  );
  // The list does not reach the bottom of the screen: the navigation bar sits
  // below it, so grow the capture by the difference rather than setting it
  // outright, and measure again after the resize.
  for (var i = 0; i < 4; i++) {
    final viewport = tester.getRect(list);
    final goal = viewportTop + target;
    final gap = goal - viewport.bottom;
    if (gap.abs() < 0.5) break;
    tester.view.physicalSize = Size(
      tester.view.physicalSize.width,
      tester.view.physicalSize.height + gap * 3,
    );
    await tester.pumpAndSettle();
  }
  expect(cut(), isEmpty,
      reason: 'a card or a line of text is cut by the navigation bar');
  // ignore: avoid_print
  print('capture height: ${tester.view.physicalSize.height}');
}

Future<void> _write(
  WidgetTester tester,
  GlobalKey key,
  String lang,
  String name,
) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('store/frames/$lang')..createSync(recursive: true);
    final bytes = data.buffer.asUint8List();
    File('${dir.path}/$name.png').writeAsBytesSync(bytes);
    image.dispose();
    // ignore: avoid_print
    print('wrote store/frames/$lang/$name.png (${bytes.length} bytes)');
  });
}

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
    // A real month, not an empty one: a payday on the 1st, a plan per category,
    // spending that has gone through about sixty per cent of each envelope, and
    // three bills of which one is still to pay.
    final now = DateTime.now();
    final pStart = DateTime(now.year, now.month, 1);
    String planKey(String cat) =>
        '$cat@${pStart.year}-${pStart.month.toString().padLeft(2, '0')}-'
        '${pStart.day.toString().padLeft(2, '0')}';
    DateTime day(int d) => DateTime(pStart.year, pStart.month, d);
    SharedPreferences.setMockInitialValues({
      'locale': lang,
      'payday': 1,
      'plans': jsonEncode({
        planKey('home'): 1200000,
        planKey('food'): 800000,
        planKey('transport'): 250000,
        planKey('health'): 150000,
        planKey('school'): 300000,
        planKey('debt'): 200000,
        planKey('saving'): 300000,
        planKey('other'): 100000,
      }),
      'entries': jsonEncode([
        {'id': 'e1', 'cat': 'home', 'cents': 42000, 'date': day(3).toIso8601String()},
        {'id': 'e2', 'cat': 'home', 'cents': 28500, 'date': day(6).toIso8601String()},
        {'id': 'e3', 'cat': 'home', 'cents': 61500, 'date': day(11).toIso8601String()},
        {'id': 'e4', 'cat': 'food', 'cents': 64000, 'date': day(2).toIso8601String()},
        {'id': 'e5', 'cat': 'food', 'cents': 88300, 'date': day(5).toIso8601String()},
        {'id': 'e6', 'cat': 'food', 'cents': 72150, 'date': day(9).toIso8601String()},
        {'id': 'e7', 'cat': 'food', 'cents': 41900, 'date': day(12).toIso8601String()},
        {'id': 'e8', 'cat': 'transport', 'cents': 32000, 'date': day(4).toIso8601String()},
        {'id': 'e9', 'cat': 'transport', 'cents': 27500, 'date': day(8).toIso8601String()},
        {'id': 'e10', 'cat': 'health', 'cents': 24000, 'date': day(7).toIso8601String()},
        {'id': 'e11', 'cat': 'school', 'cents': 96000, 'date': day(2).toIso8601String()},
        {'id': 'e12', 'cat': 'school', 'cents': 64500, 'date': day(10).toIso8601String()},
        {'id': 'e13', 'cat': 'debt', 'cents': 75000, 'date': day(5).toIso8601String()},
        {'id': 'e14', 'cat': 'saving', 'cents': 100000, 'date': day(1).toIso8601String()},
        {'id': 'e15', 'cat': 'other', 'cents': 31000, 'date': day(13).toIso8601String()},
      ]),
      'bills': jsonEncode([
        {'id': 'b1', 'en': 'Rent', 'ar': 'الإيجار', 'cat': 'home', 'cents': 950000, 'day': 1},
        {'id': 'b2', 'en': 'Internet', 'ar': 'الإنترنت', 'cat': 'home', 'cents': 38000, 'day': 12},
        {'id': 'b3', 'en': 'Phone', 'ar': 'الهاتف', 'cat': 'home', 'cents': 21500, 'day': 8},
      ]),
      'done': ['b1', 'b3'],
    });
    final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/tmp/sdk/flutter';
    await _font('MaterialIcons', [
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    // Fonts come from the repo and from FLUTTER_ROOT, which `flutter test`
    // sets: a path outside those two is green on the machine it was written on
    // and missing everywhere else. The app draws with Almarai, so the capture
    // registers the same family the theme asks for.
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) {
      fail('FLUTTER_ROOT is not set; without it the icon font is missing and '
          'every icon in the frame is a box');
    }
    for (final (family, path) in [
      ('Almarai', 'assets/fonts/Almarai-Regular.ttf'),
      ('Noto Sans', 'assets/fonts/NotoSans-Regular.ttf'),
      ('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      final loader = FontLoader(family)
        ..addFont(
          Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
        );
      await loader.load();
    }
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
    // The period tab with a real month in it, then the course tab.
    // The list must not be cut by the navigation bar: scroll to an offset where
    // a card ends exactly at the list's bottom edge and no line of text is cut.
    await _fitToCardEdge(tester);
    await _write(tester, key, lang, '01-period');
    await tester.tap(find.byIcon(Icons.menu_book));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    await _write(tester, key, lang, '02-course');

  });
}
