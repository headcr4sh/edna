import 'dart:io' show File;

import 'package:edna/app_settings.dart' show settingsSecretKeys;
import 'package:edna/preferences.dart' show isPreferenceKey, preferences;
import 'package:flutter_test/flutter_test.dart';

import 'mock_preferences.dart';

void main() {
  test('keys no part of E.D.N.A. uses are removed at the start', () async {
    mockPreferences({
      'app.mode': 'client',
      'network.pairedServers': '[]',
      'rescue.fuelRats.nickname': 'Jameson',
      // Of the old interface of the plugin, and of settings dropped since.
      'flutter.app.mode': 'server',
      'app.expertMode': true,
      // Secrets never belong here.
      'edsm.apiKey': 'plain',
    });

    final prefs = await preferences();

    expect(prefs.keys, {
      'app.mode',
      'network.pairedServers',
      'rescue.fuelRats.nickname',
    });
  });

  test('a release build keeps what only developer builds read', () async {
    mockPreferences({
      'frontier.clientId': '0e3c1f5a-7d2b-4c8e-9a61-2f4b8d7c6e10',
      // No longer configurable.
      'frontier.redirectUri': 'https://edna.example:7500/oauth/callback',
    });

    final prefs = await preferences();

    expect(prefs.keys, {'frontier.clientId'});
  });

  test('everything shares one store', () async {
    final first = await preferences();
    await first.setString('app.mode', 'server');

    expect(identical(await preferences(), first), isTrue);
  });

  // A key missing from the lists would lose its setting at every start.
  test('every key the code keeps preferences under is listed', () {
    const secrets = {'network.identity'};
    final declared = <String>[
      for (final file in [
        'lib/app_settings.dart',
        'lib/network/trust.dart',
        'lib/web_client/web_connection.dart',
      ])
        for (final m in RegExp(
          r"^const _\w+ = '([^']+)';",
          multiLine: true,
        ).allMatches(File(file).readAsStringSync()))
          m[1]!,
    ];
    expect(declared, isNotEmpty);
    final unlisted = [
      for (final key in declared)
        if (!secrets.contains(key) &&
            !settingsSecretKeys.contains(key) &&
            !isPreferenceKey(key.endsWith('.') ? '${key}x' : key))
          key,
    ];
    expect(unlisted, isEmpty);
  });
}
