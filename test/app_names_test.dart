import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The name under the icon is one name, in every language the app ships, and
/// both store names carry it.
///
/// The icon name is a product name and has to agree everywhere it is drawn: the
/// Android label, the iOS display name, and the per-language override on each.
/// The store names are not held to that exact string, because a listing adds a
/// descriptor for search and a launcher label cannot carry one. What they are
/// held to is that they contain the icon name, so a listing can say
/// "Budget Planner: Bills & Goals" but not a different product.
///
/// That split is deliberate. Pinning a store title into this file as a constant
/// would make the test stop watching the thing it exists for: it found three
/// different names in four places on 2026-12-17 (icon "Budget Planner", Play
/// "Budget Planner: Bills & Goals", Apple "50/30/20 Budget Planner: Bills"),
/// and only the icon name is asserted here as one name.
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

  /// The metadata directory for [locale] under [store]. The directory may be
  /// the bare language or a region-tagged form (ar or ar-SA), so match on the
  /// language prefix: each store has its own code for it and this test must not
  /// decide that question.
  String storeDir(String store, String locale) {
    final dirs = Directory('fastlane/metadata/$store')
        .listSync()
        .whereType<Directory>()
        .map((d) => d.path.split('/').last)
        .where((d) => d == locale || d.startsWith('$locale-'))
        .toList();
    expect(
      dirs,
      isNotEmpty,
      reason: 'no $store metadata directory for $locale',
    );
    return dirs.first;
  }

  /// The Play listing title for [locale].
  String playTitle(String locale) {
    final dir = storeDir('android', locale);
    return read('fastlane/metadata/android/$dir/title.txt').trim();
  }

  /// The App Store name for [locale], which nothing else in the repo read.
  String appleName(String locale) {
    final dir = storeDir('ios', locale);
    return read('fastlane/metadata/ios/$dir/name.txt').trim();
  }

  test('the icon name is one name, and both store names carry it', () {
    final android = androidName('android/app/src/main/res/values/strings.xml');
    final ios = plistDisplayName('ios/Runner/Info.plist');
    expect(ios, android, reason: 'iOS and Android show different names');
    expect(
      playTitle('en'),
      contains(android),
      reason: 'the Play title does not carry the icon name',
    );
    expect(
      appleName('en'),
      contains(android),
      reason: 'the App Store name does not carry the icon name',
    );

    final locales = plistLocalizations(
      'ios/Runner/Info.plist',
    ).where((l) => l != 'en').toList();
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
      final androidLocale = androidName(androidPath);
      final iosLocale = iosName(iosPath);
      expect(
        iosLocale,
        androidLocale,
        reason: '$locale says different words per platform',
      );
      expect(
        playTitle(locale),
        contains(androidLocale),
        reason: 'the $locale Play title does not carry the icon name',
      );
      expect(
        appleName(locale),
        contains(androidLocale),
        reason: 'the $locale App Store name does not carry the icon name',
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
