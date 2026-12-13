import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app shows ads. No user-facing text may claim otherwise.
void main() {
  test('no ad-free claims in code, listings or README', () {
    final patterns = [
      RegExp(r'ad[\s-]?free', caseSensitive: false),
      RegExp(
        r'(without|no|remove|hide)\s+(the\s+)?(ads|banner)',
        caseSensitive: false,
      ),
      RegExp(r'sem\s+(an[uú]ncios|propaganda)', caseSensitive: false),
      RegExp(r'remover\s+an[uú]ncios', caseSensitive: false),
      RegExp(r'sin\s+anuncios|quitar\s+anuncios', caseSensitive: false),
      RegExp(r'reklams[ıi]z|reklamlar[ıi]\s+kald[ıi]r', caseSensitive: false),
      RegExp('بدون إعلانات|بلا إعلانات|إزالة الإعلانات|خالٍ من الإعلانات'),
      RegExp('विज्ञापन\\s*(मुक्त|हटाएं)'),
    ];
    final files = <File>[];
    for (final root in ['lib', 'fastlane']) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      for (final e in dir.listSync(recursive: true)) {
        if (e is File &&
            RegExp(r'\.(dart|txt|md|arb|json)$').hasMatch(e.path)) {
          files.add(e);
        }
      }
    }
    final readme = File('README.md');
    if (readme.existsSync()) files.add(readme);
    expect(files, isNotEmpty, reason: 'the subject of this test must not be empty, or it passes over nothing');
    for (final f in files) {
      final text = f.readAsStringSync();
      for (final p in patterns) {
        expect(
          p.hasMatch(text),
          isFalse,
          reason: '${f.path} matches ${p.pattern}',
        );
      }
    }
  });
}
