import 'package:edna/app_settings.dart';
import 'package:edna/network/trust.dart';
import 'package:edna/secrets/secrets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'memory_secret_store.dart';
import '../mock_preferences.dart';
import 'package:edna/preferences.dart' show preferences;

void main() {
  test(
    'secrets go to the credential store, never to the preferences',
    () async {
      mockPreferences({});
      final prefs = await preferences();
      final system = MemorySecretStore();
      final secrets = Secrets(store: system);
      await secrets.load(const ['k']);
      expect(secrets['k'], isNull);
      await secrets.write('k', 'v1');
      expect(secrets['k'], 'v1');
      expect(system.secrets['k'], 'v1');
      expect(prefs.getString('k'), isNull);

      // The next run finds it.
      final next = Secrets(store: system);
      await next.load(const ['k']);
      expect(next['k'], 'v1');

      await next.write('k', '');
      expect(next['k'], isNull);
      expect(system.secrets, isEmpty);
    },
  );

  test('writes land in the order they were made', () async {
    mockPreferences({});
    final system = MemorySecretStore();
    final secrets = Secrets(store: system);
    for (var i = 0; i < 5; i++) {
      secrets.write('k', 'rt-$i').ignore();
    }
    await secrets.saved;
    expect(system.secrets['k'], 'rt-4');
  });

  group('without a credential store', () {
    test('a new secret is kept for this run only', () async {
      mockPreferences({});
      final prefs = await preferences();
      final secrets = Secrets(store: const NoSecretStore());
      await secrets.load(const ['k']);
      await secrets.write('k', 'v');
      expect(secrets.unavailable, isTrue);
      expect(secrets['k'], 'v');
      expect(prefs.getString('k'), isNull);
    });
  });

  test('API keys and MCP token are secrets', () async {
    mockPreferences({});
    final system = MemorySecretStore()
      ..secrets.addAll({
        'edsm.apiKey': 'edsm-key',
        'inara.apiKey': 'inara-key',
        'mcp.token': 'mcp-token',
      });
    Secrets.instance = Secrets(store: system);
    final settings = await EdnaAppSettings().initialize();
    final prefs = await preferences();
    expect(settings.edsmApiKey, 'edsm-key');
    expect(settings.inaraApiKey, 'inara-key');
    expect(settings.mcpToken, 'mcp-token');
    for (final key in settingsSecretKeys) {
      expect(prefs.getString(key), isNull, reason: key);
    }

    settings
      ..edsmApiKey = ' other '
      ..renewMcpToken();
    await Secrets.instance.saved;
    expect(system.secrets['edsm.apiKey'], 'other');
    expect(system.secrets['mcp.token'], isNot('mcp-token'));
    expect(prefs.keys.intersection(settingsSecretKeys.toSet()), isEmpty);
  });

  test('the generic Inara key is a plain preference, moved from the '
      'credential store once; the personal key stays a secret', () async {
    mockPreferences({});
    final system = MemorySecretStore()
      ..secrets.addAll({
        'inara.applicationKey': 'generic',
        'inara.apiKey': 'personal',
      });
    Secrets.instance = Secrets(store: system);
    final settings = await EdnaAppSettings().initialize();
    await Secrets.instance.saved;
    final prefs = await preferences();
    expect(settings.inaraApplicationKey, 'generic');
    expect(prefs.getString('inara.applicationKey'), 'generic');
    expect(system.secrets.containsKey('inara.applicationKey'), isFalse);
    expect(settings.inaraApiKey, 'personal');
    expect(system.secrets['inara.apiKey'], 'personal');
    expect(prefs.getString('inara.apiKey'), isNull);

    settings.inaraApplicationKey = ' other ';
    await Future<void>.delayed(Duration.zero);
    expect(prefs.getString('inara.applicationKey'), 'other');
    expect(system.secrets.containsKey('inara.applicationKey'), isFalse);
    settings.inaraApplicationKey = null;
    await Future<void>.delayed(Duration.zero);
    expect(settings.inaraApplicationKey, isNull);
  });

  test('the private key of the instance is a secret', () async {
    mockPreferences({});
    final system = MemorySecretStore();
    Secrets.instance = Secrets(store: system);
    final prefs = await preferences();
    final trust = await EdnaTrust.separate(
      secrets: Secrets.instance,
    ).initialize(store: prefs);
    expect(system.secrets['network.identity'], contains('privateKey'));
    expect(prefs.getString('network.identity'), isNull);

    // The next run is the same instance.
    final again = await EdnaTrust.separate(
      secrets: Secrets.instance,
    ).initialize(store: prefs);
    expect(again.identity.id, trust.identity.id);
  });
}
