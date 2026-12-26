// lib/ must not read the wall clock directly.
//
// A frame drawn from DateTime.now() is a picture of the day the capture ran, so
// a golden taken today fails tomorrow and a re-shoot that changes nothing looks
// like a change. budgetplanner had 35 of these across 15 files on 23 December,
// including the capture seed, which placed every seeded expense at
// now.subtract(daysAgo) - so every date in every seeded frame moved with the day.
//
// The fix is package:clock: lib reads clock.now(), and a test pins the instant
// with withClock(Clock.fixed(...)). That is why this guard has no exemption: the
// seam is the package, so the string below appears nowhere in lib/.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no direct wall-clock read under lib/', () {
    final offenders = <String>[];
    final lib = Directory('lib');
    expect(lib.existsSync(), isTrue,
        reason: 'run this from the repository root, where lib/ lives');
    for (final entity in lib.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final code = line.trimLeft();
        if (code.startsWith('//')) continue;
        if (line.contains('DateTime.now')) {
          offenders.add('${entity.path}:${i + 1}  ${line.trim()}');
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'a picture drawn from DateTime.now() changes with the day. Read '
            'the date through package:clock - clock.now() in lib, withClock in '
            'the shot test that pins the instant:\n${offenders.join('\n')}');
  });
}
