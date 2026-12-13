import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/store.dart';
import 'package:budgetplanner/core/strings.dart';
import 'package:budgetplanner/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app carries a string table for every language in kLocales. Until now it
/// never told the framework which languages those were: no supportedLocales,
/// no delegates. Nothing could check that the language the app promises is the
/// one it delivers, and the framework's own strings (the date picker, the text
/// selection menu) came out in English inside an Arabic screen.
///
/// These two read the declaration and the resolved strings, so a table added to
/// kLocales without a matching supportedLocales entry fails here instead of
/// shipping a language the app cannot actually show.
void main() {
  Future<Store> open(WidgetTester tester, {String locale = 'ar'}) async {
    SharedPreferences.setMockInitialValues({'locale': locale, 'payday': 25});
    final store = await Store.open();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BudgetPlanner(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('every string table the app ships is a supported locale',
      (tester) async {
    await open(tester);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final declared = app.supportedLocales.map((l) => l.languageCode).toList();
    expect(declared, kLocales,
        reason: 'supportedLocales must be exactly the tables in kLocales');
    expect(declared, contains('ar'));
    expect(declared, contains('en'));
    // No table means no language: a code in supportedLocales that has no
    // table would resolve to English keys with Arabic layout.
    for (final code in declared) {
      expect(S.debugKeys(code), isNotEmpty,
          reason: 'no string table for $code');
    }
  });

  testWidgets('the framework speaks the app language too', (tester) async {
    await open(tester, locale: 'ar');
    final context = tester.element(find.byType(Scaffold).first);
    final material = MaterialLocalizations.of(context);
    expect(Localizations.localeOf(context).languageCode, 'ar');
    // The framework's own word, not ours: our tables have no 'Cancel' key for
    // this label, so an English word here means the delegate never loaded.
    expect(material.cancelButtonLabel, isNot('Cancel'));
  });

  testWidgets('English stays English', (tester) async {
    await open(tester, locale: 'en');
    final context = tester.element(find.byType(Scaffold).first);
    expect(Localizations.localeOf(context).languageCode, 'en');
    expect(MaterialLocalizations.of(context).cancelButtonLabel, 'Cancel');
  });
}
