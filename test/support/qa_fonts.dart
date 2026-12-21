import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the test renderer's pinned fonts before each widget test.
Future<void> loadQaFonts() => _loadQaFonts();

Future<void> _loadQaFonts() async {
  final sdk = Platform.environment['FLUTTER_ROOT'];
  if (sdk == null || sdk.isEmpty) {
    fail(
      'QA fonts: FLUTTER_ROOT is unset; the frame harness will not use host fallbacks.',
    );
  }

  final iconFont = File(
    '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (!iconFont.existsSync() || iconFont.lengthSync() < 10000) {
    fail(
      'QA fonts: MaterialIcons font is missing from the pinned Flutter SDK at ${iconFont.path}.',
    );
  }
  await _loadFont('MaterialIcons', [iconFont.path]);
  final mergedFonts = _mergedQaFonts();
  await _loadFont('Roboto', mergedFonts);
  await _loadFont('LatinFallback', mergedFonts);
}

List<String> _mergedQaFonts() {
  final script = File('tool/merge_qa_fonts.py');
  if (!script.existsSync()) {
    fail('QA fonts: ${script.path} is missing.');
  }
  final run = Process.runSync('python3', [script.path]);
  if (run.exitCode != 0) {
    fail(
      'QA fonts: merge_qa_fonts.py failed (exit ${run.exitCode}).\n'
      '${run.stdout}${run.stderr}',
    );
  }
  final paths = [
    'build/qa_fonts/NotoMerged-Regular.ttf',
    'build/qa_fonts/NotoMerged-Bold.ttf',
  ];
  for (final path in paths) {
    final face = File(path);
    if (!face.existsSync() || face.lengthSync() < 10000) {
      fail('QA fonts: merge produced no usable $path.');
    }
  }
  return paths;
}

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    final face = File(path);
    if (!face.existsSync()) {
      fail('QA fonts: required face $path is missing.');
    }
    loader.addFont(Future.value(ByteData.sublistView(face.readAsBytesSync())));
  }
  await loader.load();
}
