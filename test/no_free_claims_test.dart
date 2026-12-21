import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Apple Guideline 2.3.7: no free/price/discount claim may sit inside
/// the app screens that store screenshots show. Every user-visible
/// string lives in lib/core/strings.dart, so the guard scans its
/// values: the word free and its Arabic forms never come back.
void main() {
  test('no free claim in any user-visible string', () {
    final source = File('lib/core/strings.dart').readAsStringSync();
    // String values only: keys and code identifiers are not shown.
    final values = RegExp(r":\s*'((?:[^'\\]|\\.)*)'")
        .allMatches(source)
        .map((m) => m.group(1)!)
        .toList();
    expect(values.length, greaterThan(200),
        reason: 'the guard must scan the real string table, not nothing');
    final banned = [
      RegExp(r'\bfree\b', caseSensitive: false),
      RegExp('مجان'),
    ];
    for (final value in values) {
      for (final pattern in banned) {
        expect(pattern.hasMatch(value), isFalse,
            reason: 'user-visible string "$value" matches ${pattern.pattern}');
      }
    }
  });
}
