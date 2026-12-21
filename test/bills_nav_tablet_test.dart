import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/main.dart';

/// Omar personal, 2026-12-21: at tablet width the Arabic bills tile
/// would not open the bills page for capture, while English did.
/// The tile now carries a stable key; this walks the real app root at
/// 720dp in both languages and opens bills by that key.
void main() {
  for (final locale in ['ar', 'en']) {
    testWidgets('bills page opens from Today at 720dp ($locale)',
        (tester) async {
      SharedPreferences.setMockInitialValues({'locale': locale});
      final store = await Store.open();
      tester.view.physicalSize = const Size(720, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(BudgetPlanner(store: store));
      await tester.pumpAndSettle();
      final tile = find.byKey(const ValueKey('today-section-bills'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final s = S(locale);
      expect(find.text(s.t('bills_title')), findsOneWidget);
      expect(find.text(s.t('bills_intro')), findsOneWidget);
    });
  }
}
