import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/features/paydays_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A pushed screen sits above the home screen's Directionality, so it inherits
/// the MaterialApp default, which is left to right. The paydays screen was
/// pushed from the period screen and laid an Arabic page out left to right.
void main() {
  testWidgets('the paydays screen follows the app direction', (tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'ar'});
    final store = await Store.open();
    await tester.pumpWidget(
      MaterialApp(
        home: PaydaysPage(store: store, s: S('ar'), today: DateTime.now()),
      ),
    );
    await tester.pumpAndSettle();
    final directions = tester
        .widgetList<Directionality>(find.byType(Directionality))
        .map((d) => d.textDirection);
    expect(directions, contains(TextDirection.rtl));
    expect(find.text(S('ar').t('paydays_view_title')), findsOneWidget);
  });
}
