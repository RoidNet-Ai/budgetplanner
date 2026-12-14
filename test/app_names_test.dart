import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The name under the icon is one name, in every language the app ships.
///
/// Four places carry it and nothing made them agree: the Android label, the
/// iOS display name, the Arabic override on each, and the store title. They
/// disagreed three ways in these two apps, which is how an Arabic phone came
/// to show an English name under the icon. So this reads the files the
/// builders read, not a constant, and fails on any disagreement.
///
/// It also checks the iOS wiring: a localisation file that is not in the Xcode
/// project never reaches the bundle, so a correct-looking ar.lproj that no
/// build copies is exactly the defect this exists for.
void main() {
  String read(String path) {
    final f = File(path);
    expect(f.existsSync(), isTrue, reason: '$path is missing');
    return f.readAsStringSync();
  }

  String androidName(String path) {
    final m = RegExp(
      r'<string name="app_name">(.*?)</string>',
      dotAll: true,
    ).firstMatch(read(path));
    expect(m, isNotNull, reason: '$path has no app_name');
    return m!.group(1)!.replaceAll('&amp;', '&').trim();
  }

  String iosName(String path) {
    final text = read(path);
    final m = RegExp(
      r'"CFBundleDisplayName"\s*=\s*"(.*?)";',
      dotAll: true,
    ).firstMatch(text);
    expect(m, isNotNull, reason: '$path has no CFBundleDisplayName');
    return m!.group(1)!.trim();
  }

  String plistDisplayName(String path) {
    final text = read(path);
    final m = RegExp(
      r'<key>CFBundleDisplayName</key>\s*<string>(.*?)</string>',
      dotAll: true,
    ).firstMatch(text);
    expect(m, isNotNull, reason: '$path has no CFBundleDisplayName');
    return m!.group(1)!.replaceAll('&amp;', '&').trim();
  }

  Set<String> plistLocalizations(String path) {
    final text = read(path);
    final block = RegExp(
      r'<key>CFBundleLocalizations</key>\s*<array>(.*?)</array>',
      dotAll: true,
    ).firstMatch(text);
    expect(block, isNotNull, reason: '$path lists no CFBundleLocalizations');
    return RegExp(
      r'<string>(.*?)</string>',
    ).allMatches(block!.group(1)!).map((m) => m.group(1)!.trim()).toSet();
  }

  /// The store title for [locale]. The directory may be the bare language or a
  /// region-tagged form (ar or ar-SA), so match on the language prefix: the
  /// store has its own code for it and this test must not decide that question.
  String storeTitle(String locale) {
    final dirs = Directory('fastlane/metadata/android')
        .listSync()
        .whereType<Directory>()
        .map((d) => d.path.split('/').last)
        .where((d) => d == locale || d.startsWith('$locale-'))
        .toList();
    expect(dirs, isNotEmpty, reason: 'no store metadata directory for $locale');
    return read('fastlane/metadata/android/${dirs.first}/title.txt').trim();
  }

  test('the default name is one name across Android, iOS and the store', () {
    final android = androidName(
      'android/app/src/main/res/values/strings.xml',
    );
    final ios = plistDisplayName('ios/Runner/Info.plist');
    expect(ios, android, reason: 'iOS and Android show different names');
    expect(storeTitle('en'), android, reason: 'the store title disagrees');
  });

  test('every locale the app ships overrides the name on both platforms', () {
    final locales = plistLocalizations('ios/Runner/Info.plist')
        .where((l) => l != 'en')
        .toList();
    expect(locales, isNotEmpty, reason: 'the app ships no second language');
    for (final locale in locales) {
      final androidPath =
          'android/app/src/main/res/values-$locale/strings.xml';
      final iosPath = 'ios/Runner/$locale.lproj/InfoPlist.strings';
      expect(
        File(androidPath).existsSync(),
        isTrue,
        reason: 'no Android override for $locale, so it shows the English name',
      );
      expect(
        File(iosPath).existsSync(),
        isTrue,
        reason: 'no iOS override for $locale, so it shows the English name',
      );
      final android = androidName(androidPath);
      final ios = iosName(iosPath);
      expect(ios, android, reason: '$locale says different words per platform');
      expect(
        storeTitle(locale),
        android,
        reason: 'the $locale store title disagrees with the icon name',
      );
    }
  });

  test('the iOS override is wired into the Xcode project', () {
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    // A file in the repo that no build copies is the same as no file at all.
    expect(
      project.contains('InfoPlist.strings'),
      isTrue,
      reason: 'the Xcode project never copies InfoPlist.strings',
    );
    final regions = RegExp(
      r'knownRegions = \((.*?)\);',
      dotAll: true,
    ).firstMatch(project);
    expect(regions, isNotNull, reason: 'no knownRegions in the project');
    final known = regions!.group(1)!;
    for (final locale in plistLocalizations('ios/Runner/Info.plist')) {
      if (locale == 'en') continue;
      expect(
        known.contains(locale),
        isTrue,
        reason: '$locale is not a known region, so Xcode drops the override',
      );
      expect(
        project.contains('$locale.lproj/InfoPlist.strings'),
        isTrue,
        reason: '$locale.lproj/InfoPlist.strings is not referenced',
      );
    }
  });
}
