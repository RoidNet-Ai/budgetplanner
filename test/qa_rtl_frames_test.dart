// Frames proving direction comes from the app root in Arabic.
//   QA_SHOTS=1 flutter test --update-goldens test/qa_rtl_frames_test.dart
// Output: test/goldens/paydays-root-390.png, dialog-root-390.png
//
// Both screens are reached through the real app widget, so what the frame shows
// is what the root's Directionality produces, not a wrapper a test supplied. A
// frame taken inside a test's own Directionality would prove nothing: it would
// pass whether or not the app sets direction at the root.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/period.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';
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

void main() {
  testWidgets(
    'paydays page and a dialog, in Arabic, from the app root',
    skip: Platform.environment['QA_SHOTS'] == null,
    (tester) async {
      const noto = '/usr/share/fonts/truetype/noto';
      // The Arabic face has no glyph for the no-break space the date label
      // puts between the day and the month, and a space does not trigger font
      // fallback, so it drew a tofu box in the frame. A face that has it goes
      // in the same family, which is where the engine looks first.
      await _font('Roboto', [
        '$noto/NotoSansArabic-Regular.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
        '$noto/NotoSans-Regular.ttf',
      ]);
      await _font('LatinFallback', [
        '$noto/NotoSans-Regular.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      ]);
      await _font('MaterialIcons', [
        '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);

      SharedPreferences.setMockInitialValues({'locale': 'ar', 'payday': 25});
      final store = await Store.open();
      await store.setCategories([
        const Category(
          id: 'home',
          nameEn: 'Home and bills',
          nameAr: 'البيت والفواتير',
          plannedCents: 180000,
        ),
      ]);
      await store.setBills([
        const Bill(
          id: 'rent',
          nameEn: 'Rent',
          nameAr: 'الإيجار',
          categoryId: 'home',
          cents: 180000,
          dayOfMonth: 26,
        ),
        const Bill(
          id: 'phone',
          nameEn: 'Phone',
          nameAr: 'الهاتف',
          categoryId: 'home',
          cents: 4500,
          dayOfMonth: 5,
        ),
      ]);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(BudgetPlanner(store: store));
      await tester.pumpAndSettle();

      // A pushed page, reached the way the app reaches it.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              PaydaysPage(store: store, s: S('ar'), today: DateTime.now()),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(PaydaysPage),
        matchesGoldenFile('goldens/paydays-root-390.png'),
      );

      navigator.pop();
      await tester.pumpAndSettle();
      // One of the six dialogs that used to inherit left to right: the record
      // spending dialog, opened from its own button on the period screen.
      final add = find.text(S('ar').t('add_spending'));
      await tester.scrollUntilVisible(add, 400);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/dialog-root-390.png'),
      );
    },
  );
}
