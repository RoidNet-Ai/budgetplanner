import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Scrolls the page so neither frame edge cuts a glyph, and returns the offset
/// it settled on.
///
/// A store frame that slices a line of text at its edge reads as a broken
/// screen, so the frame has to start and end in a band of space: the list's
/// viewport edges both have to land between drawn glyphs.
///
/// A frame that opens on the top border of a text field, with the field's sides
/// running off behind the app bar, looks broken even when no letter is cut, and
/// so does a card cut through its middle, so an offset that also clears the
/// fields, buttons and cards is preferred when one exists. A 584 pixel window cannot always land between two cards at both ends
/// at once, so the glyph rule is the one that must hold, and the box rule only
/// decides which clear offset to take.
///
/// The walk is one pixel at a time because a gap between two lines of text can
/// be four pixels tall, and it re-measures at every step because a list builds
/// only the rows near the viewport: scrolling brings new rows into the edge it
/// just cleared. It fails, naming the frame and the sliced band, rather than
/// quietly shipping a broken frame.
Future<double> alignFrameEdges(
  WidgetTester tester, {
  bool fromEnd = false,
  String label = 'frame',
}) async {
  // A page may hold more than one scrollable: a chip row, a field's own
  // scroller. The frame edge is decided by the one that scrolls the page, so
  // take the vertical one with the most room to move.
  ScrollableState? best;
  for (final e in find.byType(Scrollable, skipOffstage: false).evaluate()) {
    final state = (e as StatefulElement).state as ScrollableState;
    if (state.position.axis != Axis.vertical) continue;
    if (best == null ||
        state.position.maxScrollExtent > best.position.maxScrollExtent) {
      best = state;
    }
  }
  expect(best, isNotNull, reason: '$label: no vertical scrollable to align');
  final position = best!.position;

  final listBox = best.context.findRenderObject()! as RenderBox;
  final viewport = listBox.localToGlobal(Offset.zero) & listBox.size;
  final top = viewport.top;
  final bottom = viewport.bottom;

  // Four pixels of air on each side of an edge. A line's box is its line height,
  // not its ink: Arabic ascenders and diacritics reach above it, so a frame
  // that stops at the box shows a sliver of a letter. A line built during the
  // walk can also grow by a few pixels on a later frame, once its font metrics
  // settle, so the air has to absorb that too or a frame that measured clean
  // still ships a sliced line.
  const air = 4.0;

  bool clear(List<List<double>> bands) {
    for (final b in bands) {
      if (b[0] - air < top && top < b[1] + air) return false;
      if (b[0] - air < bottom && bottom < b[1] + air) return false;
    }
    return true;
  }

  // One line at a time. A paragraph is a single render object and its box
  // covers the gaps between its own lines, so measuring the box would call a
  // frame cut between two lines of one paragraph a sliced glyph. The selection
  // boxes come back one per line, which is the line's own band.
  //
  // skipOffstage: false, because a row that straddles the frame edge is built
  // and painted up to the clip, yet the default finder calls it offstage and
  // would leave out exactly the glyphs this function exists to find.
  // Only the glyphs inside the scrolling body are cut by the frame edge. A
  // pinned header above the viewport sits across the edge without being
  // clipped by it, and counting it would leave the frame with no clean offset
  // at all.
  bool inside(RenderObject ro) {
    RenderObject? p = ro;
    while (p != null) {
      if (identical(p, listBox)) return true;
      p = p.parent;
    }
    return false;
  }

  List<List<double>> glyphs() {
    final bands = <List<double>>[];
    for (final e in find.byType(RichText, skipOffstage: false).evaluate()) {
      final ro = e.renderObject;
      if (ro is! RenderParagraph || !ro.hasSize || !inside(ro)) continue;
      final tl = ro.localToGlobal(Offset.zero);
      final plain = ro.text.toPlainText();
      final lines = plain.isEmpty
          ? const <TextBox>[]
          : ro.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: plain.length),
            );
      if (lines.isEmpty) {
        bands.add([tl.dy, tl.dy + ro.size.height]);
        continue;
      }
      for (final b in lines) {
        bands.add([tl.dy + b.top, tl.dy + b.bottom]);
      }
    }
    return bands;
  }

  List<List<double>> boxes() {
    final bands = <List<double>>[];
    for (final finder in <Finder>[
      find.byType(InputDecorator, skipOffstage: false),
      find.byType(FilledButton, skipOffstage: false),
      find.byType(OutlinedButton, skipOffstage: false),
      find.byType(Card, skipOffstage: false),
    ]) {
      for (final e in finder.evaluate()) {
        final ro = e.renderObject;
        if (ro is! RenderBox || !ro.hasSize || !inside(ro)) continue;
        final tl = ro.localToGlobal(Offset.zero);
        bands.add([tl.dy, tl.dy + ro.size.height]);
      }
    }
    return bands;
  }

  // A lazy list under-reports its extent until its rows have been built, so run
  // to the far end once to learn the real length before walking back.
  if (fromEnd) {
    for (var i = 0; i < 40; i++) {
      final m = position.maxScrollExtent;
      position.jumpTo(m);
      await tester.pump();
      if (position.maxScrollExtent <= m + 0.01) break;
    }
  } else {
    position.jumpTo(0);
    await tester.pump();
  }

  // A lazy list can build a row one frame after the offset changes, so an
  // offset that looks clear on the first pump can be carrying a fresh line
  // across the edge on the next. Every candidate is measured again after a
  // second pump, and the offset is measured once more before it is returned.
  Future<bool> holds(List<List<double>> Function() bands) async {
    if (!clear(bands())) return false;
    await tester.pump();
    return clear(bands());
  }

  final glyphPicks = <double>[];
  final boxPicks = <double>[];
  var clearSeen = 0;
  var steps = 0;
  var d = position.pixels;
  final step = fromEnd ? -1.0 : 1.0;
  for (var i = 0; i < 4000; i++) {
    // The extent moves as rows are built, so the offset is clamped to what the
    // list reports now rather than trusted from the last step.
    final max = position.maxScrollExtent;
    final at = d.clamp(0.0, max);
    position.jumpTo(at);
    await tester.pump();
    // A row built by this jump lays out again on the next frame with its real
    // font metrics, so measure the settled frame, not the one it arrived in.
    await tester.pump();
    steps++;
    if (await holds(glyphs)) {
      clearSeen++;
      glyphPicks.add(at);
      if (await holds(boxes)) {
        boxPicks.add(at);
        break;
      }
    }
    if (fromEnd ? at <= 0 : at >= max) break;
    d = at + step;
  }

  double? pick;
  for (final candidate in [...boxPicks, ...glyphPicks]) {
    position.jumpTo(candidate);
    await tester.pump();
    if (await holds(glyphs)) {
      pick = candidate;
      break;
    }
  }
  if (pick == null) {
    final cut = <String>[];
    for (final b in glyphs()) {
      if (b[0] - air < top && top < b[1] + air) {
        cut.add('top ${b[0].toStringAsFixed(1)}..${b[1].toStringAsFixed(1)}');
      }
      if (b[0] - air < bottom && bottom < b[1] + air) {
        cut.add(
          'bottom ${b[0].toStringAsFixed(1)}..${b[1].toStringAsFixed(1)}',
        );
      }
    }
    fail(
      '$label: walked $steps offsets from ${fromEnd ? 'the end' : 'the top'} '
      'without finding one that leaves both edges clear of glyphs '
      '(edges at $top and $bottom, $clearSeen clear, '
      'extent ${position.maxScrollExtent}); cut: $cut',
    );
  }
  position.jumpTo(pick);
  await tester.pump();
  return pick;
}
