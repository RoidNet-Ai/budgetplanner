import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

/// On-device settings. Nothing leaves the phone.
class Store {
  Store(this._p);
  final SharedPreferences _p;
  static Future<Store> open() async =>
      Store(await SharedPreferences.getInstance());

  String get locale => _p.getString('locale') ?? AppConfig.defaultLocale;
  Future<void> setLocale(String v) => _p.setString('locale', v);

  /// Lesson ids the learner has marked as done.
  Set<String> get done =>
      (_p.getStringList('done') ?? const <String>[]).toSet();
  Future<void> setDone(Set<String> v) => _p.setStringList('done', v.toList());
}
