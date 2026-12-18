// The RevenueCat key must be carried by the app, not only by a build flag.
// Committed, NOT run (no Flutter/Dart SDK in the agent environment).
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetplanner/core/config/iap_config.dart';

void main() {
  test('key resolves without a dart-define', () {
    expect(IAPConfig.revenueCatApiKeyAndroid, isNotEmpty);
    expect(IAPConfig.revenueCatApiKeyAndroid, startsWith('goog_'));
  });
}
