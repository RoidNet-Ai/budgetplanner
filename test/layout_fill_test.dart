import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:budgetplanner/core/layout.dart';

/// Tablet pages used to end halfway down a tall screen: the content sat at
/// the top and the whole lower half stayed empty. The panes and the page
/// list now spread over the full height, and taller content still scrolls.
void main() {
  Widget box(String key) => SizedBox(
        key: ValueKey(key),
        height: 80,
        child: const ColoredBox(color: Colors.teal),
      );

  testWidgets('two panes fill a tablet height', (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TwoPane(
            padding: const EdgeInsets.all(16),
            left: [box('l1'), box('l2')],
            right: [box('r1'), box('r2'), box('r3')],
          ),
        ),
      ),
    );
    for (final key in ['l2', 'r3']) {
      final bottom = tester.getBottomLeft(find.byKey(ValueKey(key))).dy;
      expect(bottom, greaterThan(1280 - 40), reason: '$key rests at the bottom');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('page list fills a tablet height and scrolls when taller',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FillListView(
            padding: const EdgeInsets.all(16),
            children: [box('a'), box('b')],
          ),
        ),
      ),
    );
    expect(tester.getBottomLeft(find.byKey(const ValueKey('b'))).dy,
        greaterThan(1280 - 40));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FillListView(
            padding: const EdgeInsets.all(16),
            children: [for (var i = 0; i < 30; i++) box('x$i')],
          ),
        ),
      ),
    );
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('x29')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone keeps the plain list', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FillListView(
            padding: const EdgeInsets.all(16),
            children: [box('a'), box('b')],
          ),
        ),
      ),
    );
    expect(find.byType(ListView), findsOneWidget);
    expect(tester.getBottomLeft(find.byKey(const ValueKey('b'))).dy,
        lessThan(400));
  });
}
