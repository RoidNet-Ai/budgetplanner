// A box where a glyph belongs is the defect this test exists for: the app
// emitted a hyphen in the period range, the Arabic capture drew a box, and the
// only reason it did not reach a phone is that most system faces happen to carry
// that glyph. The app now carries its own faces, so every character it can put
// on screen has to be in one of them.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/strings.dart';

/// The codepoints a TrueType file actually maps, read from its cmap table.
/// Format 4 is read through its idRangeOffset rather than as a flat range: a
/// segment can claim a block of codepoints and map them all to .notdef, and a
/// checker that ignored that would pass text the font cannot draw.
Set<int> coverage(String path) {
  final bytes = ByteData.sublistView(File(path).readAsBytesSync());
  final covered = <int>{};
  final numTables = bytes.getUint16(4);
  var cmapOffset = -1;
  for (var i = 0; i < numTables; i++) {
    final rec = 12 + i * 16;
    final tag = String.fromCharCodes([
      bytes.getUint8(rec),
      bytes.getUint8(rec + 1),
      bytes.getUint8(rec + 2),
      bytes.getUint8(rec + 3),
    ]);
    if (tag == 'cmap') cmapOffset = bytes.getUint32(rec + 8);
  }
  if (cmapOffset < 0) throw StateError('$path has no cmap table');
  final subtables = bytes.getUint16(cmapOffset + 2);
  for (var i = 0; i < subtables; i++) {
    final rec = cmapOffset + 4 + i * 8;
    final sub = cmapOffset + bytes.getUint32(rec + 4);
    final format = bytes.getUint16(sub);
    if (format == 4) {
      final segX2 = bytes.getUint16(sub + 6);
      final segments = segX2 ~/ 2;
      final ends = sub + 14;
      final starts = ends + segX2 + 2;
      final deltas = starts + segX2;
      final rangeOffsets = deltas + segX2;
      for (var s = 0; s < segments; s++) {
        final start = bytes.getUint16(starts + s * 2);
        final end = bytes.getUint16(ends + s * 2);
        if (start == 0xFFFF) continue;
        final delta = bytes.getInt16(deltas + s * 2);
        final rangeOffset = bytes.getUint16(rangeOffsets + s * 2);
        for (var c = start; c <= end; c++) {
          int glyph;
          if (rangeOffset == 0) {
            glyph = (c + delta) & 0xFFFF;
          } else {
            final at = rangeOffsets + s * 2 + rangeOffset + 2 * (c - start);
            if (at + 1 >= bytes.lengthInBytes) continue;
            glyph = bytes.getUint16(at);
            if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
          }
          if (glyph != 0) covered.add(c);
        }
      }
    } else if (format == 12) {
      final groups = bytes.getUint32(sub + 12);
      for (var g = 0; g < groups; g++) {
        final at = sub + 16 + g * 12;
        final start = bytes.getUint32(at);
        final end = bytes.getUint32(at + 4);
        final glyph = bytes.getUint32(at + 8);
        if (glyph == 0) continue;
        for (var c = start; c <= end; c++) {
          covered.add(c);
        }
      }
    }
  }
  return covered;
}

void main() {
  final faces = {
    'Almarai': coverage('assets/fonts/Almarai-Regular.ttf'),
    'Noto Sans': coverage('assets/fonts/NotoSans-Regular.ttf'),
  };

  bool covered(int rune) => faces.values.any((set) => set.contains(rune));

  test('every string in the locale tables has a glyph', () {
    final missing = <String>[];
    for (final lang in kLocales) {
      final s = S(lang);
      for (final key in S.debugKeys(lang)) {
        for (final rune in s.t(key).runes) {
          if (!covered(rune)) {
            missing.add('$lang/$key U+${rune.toRadixString(16).toUpperCase()}');
          }
        }
      }
    }
    expect(missing.toSet(), isEmpty, reason: missing.toSet().join(', '));
  });

  test('every character the code writes into the UI has a glyph', () {
    // Literals in the source, not only the locale tables: the hyphen that
    // started this was a literal in the period header, and a table-only check
    // would have missed it.
    final missing = <String>[];
    final literal = RegExp(r"'([^'\\\n]|\\.)*'");
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      for (final match in literal.allMatches(file.readAsStringSync())) {
        final text = match.group(0)!;
        for (final rune in text.runes) {
          if (!covered(rune)) {
            missing.add(
              '${file.path} U+${rune.toRadixString(16).toUpperCase()} in $text',
            );
          }
        }
      }
    }
    expect(missing.toSet(), isEmpty, reason: missing.toSet().join('\n'));
  });

  test('the check can fail: a face does not cover what it does not carry', () {
    expect(faces['Noto Sans']!.contains(0x627), isFalse,
        reason: 'Noto Sans has no Arabic; if this passes the parser is not '
            'reading the cmap and the two tests above prove nothing');
    expect(faces['Almarai']!.contains(0x1F600), isFalse,
        reason: 'no emoji in the Arabic face');
    expect(faces['Almarai']!.contains(0x2013), isTrue,
        reason: 'the en dash the period range now uses');
  });

  test('the tables were read: counts, so a read that found nothing cannot pass', () {
    // Every other test here asserts that a list of misses is empty, and a table
    // read that returned nothing satisfies that trivially. The counts are
    // asserted as floors: 834 table strings and 42,650 characters measured at
    // this head in run 50027313273 on 2026-12-17, floored well under those so
    // ordinary copy edits do not trip it and an empty read does not pass it.
    var keys = 0;
    var characters = 0;
    for (final lang in kLocales) {
      final s = S(lang);
      for (final key in S.debugKeys(lang)) {
        keys++;
        characters += s.t(key).length;
      }
    }
    expect(keys, greaterThan(700),
        reason: 'only $keys table strings were read, which is too few to be the '
            'shipped copy, so a pass here would mean nothing');
    expect(characters, greaterThan(35000),
        reason: 'only $characters characters were read');
  });
}
