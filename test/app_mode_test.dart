import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:edna/app_mode.dart' show EdnaAppMode, currentPlatformIsDesktop;
import 'package:edna/app_settings.dart' show EdnaAppSettings;

/// Run the rest of this test as if E.D.N.A. was on a platform without
/// server support.
void _withoutServerSupport() {
  final original = currentPlatformIsDesktop;
  currentPlatformIsDesktop = () => false;
  addTearDown(() => currentPlatformIsDesktop = original);
}

void main() {
  test('only desktop platforms support server and dummy mode', () {
    expect(EdnaAppMode.server.isSupportedOnCurrentPlatform, isTrue);
    expect(EdnaAppMode.client.isSupportedOnCurrentPlatform, isTrue);
    expect(EdnaAppMode.dummy.isSupportedOnCurrentPlatform, isTrue);
    expect(EdnaAppMode.defaultForCurrentPlatform(), EdnaAppMode.server);

    _withoutServerSupport();
    expect(EdnaAppMode.server.isSupportedOnCurrentPlatform, isFalse);
    expect(EdnaAppMode.client.isSupportedOnCurrentPlatform, isTrue);
    expect(EdnaAppMode.dummy.isSupportedOnCurrentPlatform, isFalse);
    expect(EdnaAppMode.defaultForCurrentPlatform(), EdnaAppMode.client);
  });

  test('a saved server mode does not make a phone a server', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'app.mode': 'server',
    });
    final settings = await EdnaAppSettings().initialize();

    expect(settings.mode, EdnaAppMode.server);

    _withoutServerSupport();
    expect(settings.mode, EdnaAppMode.client);
  });
}
