// Frames of the course screen and one lesson, rendered locally.
//   QA_SHOTS=1 flutter test --update-goldens test/qa_learn_frame_test.dart
// Output: test/goldens/learn-<width>.png, lesson-12-390.png,
// lesson-12-answer-390.png. The lesson frame is the newest lesson, the one with
// arithmetic in it, because that is the text most likely to be wrong.
//
// The course screen's layout was asserted structurally and never looked at, so
// the frames exist: the list with two lessons ticked, one lesson with its
// answer shut, and the same lesson with the answer open. Two widths for the
// list because a row that fits at 390 can overflow on a small phone.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/billing.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/home_page.dart';
import 'package:budgetplanner/features/learn_tab.dart';
import 'package:budgetplanner/main.dart';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    if (!File(path).existsSync()) continue;
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

Future<void> _loadFonts() async {
  const noto = '/usr/share/fonts/truetype/noto';
  // Arabic coverage first, then a Latin font in the same family so digits and
  // punctuation are not left to a fallback that may not carry them.
  await _font('Roboto', [
    '$noto/NotoSansArabic-Regular.ttf',
    '$noto/NotoSansArabic-Bold.ttf',
  ]);
  await _font('LatinFallback', [
    '$noto/NotoSans-Regular.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
  ]);
  await _font('MaterialIcons', [
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}

ThemeData _theme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'Roboto',
  fontFamilyFallback: const ['LatinFallback'],
  colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
);

void main() {
  testWidgets(
    'course frames in Arabic',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) async {
      await _loadFonts();
      SharedPreferences.setMockInitialValues({'locale': 'ar'});
      final store = await Store.open();
      // Two lessons done, so the frame shows the tick and the chevron side by
      // side and the count above them is not zero.
      await store.setDone({'l1', 'l2'});

      for (final width in [390.0, 320.0]) {
        tester.view.physicalSize = Size(width * 3, 844 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: _theme(),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: HomePage(store: store, initialTab: 2),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await expectLater(
          find.byType(HomePage),
          matchesGoldenFile('goldens/learn-${width.toInt()}.png'),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    },
  );

  testWidgets(
    'one lesson, answer shut and open',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) async {
      await _loadFonts();
      SharedPreferences.setMockInitialValues({
        'locale': 'ar',
        'is_premium': true,
      });
      final store = await Store.open();
      // The lesson gate reads Billing.isPro, which the app sets in main(), not
      // in the widget: a test that pumps the widget alone leaves it false and
      // records a paywall instead of a lesson. Set it here, and put it back so
      // the next test in the file starts from the app's real default.
      Billing.isPro.value = true;
      addTearDown(() => Billing.isPro.value = false);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // Opened the way a person opens it, from the list, so the frame carries
      // the back arrow the pushed route really has.
      await tester.pumpWidget(
        BudgetPlanner(store: store, themeOverride: _theme()),
      );
      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      // The twelfth lesson is below the fold, so scroll to it the way a person
      // would rather than resizing the frame to make it fit.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('lesson-12')),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('lesson-12')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(LessonPage),
        matchesGoldenFile('goldens/lesson-12-390.png'),
      );
      // The same lesson with the answer open, which is the other half of the
      // flow: the answer must read as part of the lesson, not as a stray line.
      // The lesson is paged now and the question and its answer sit on the last
      // page, so walk to the end the way a person would; asking the first page
      // for the button is what broke this test when the lesson grew pages.
      final showAnswer = find.byKey(const ValueKey('lesson-show-answer'));
      for (var step = 0; step < LessonPage.pageCount; step++) {
        if (showAnswer.evaluate().isNotEmpty) break;
        await tester.tap(find.byKey(const ValueKey('lesson-next')));
        await tester.pumpAndSettle();
      }
      expect(showAnswer, findsOneWidget);
      await tester.scrollUntilVisible(
        showAnswer,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(showAnswer);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(LessonPage),
        matchesGoldenFile('goldens/lesson-12-answer-390.png'),
      );
    },
  );
}
