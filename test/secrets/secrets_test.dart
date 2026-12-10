import 'package:edna/app_settings.dart';
import 'package:edna/network/trust.dart';
import 'package:edna/secrets/secret_store.dart';
import 'package:edna/secrets/secrets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_secret_store.dart';

/// A credential store which can be reached until [down].
class _Flaky extends MemorySecretStore {
  bool down = false;

  @override
  Future<void> write(final String key, final String value) {
    if (down) throw const SecretStoreUnavailable('gone');
    return super.write(key, value);
  }
}

void main() {
  test(
    'secrets go to the credential store, never to the preferences',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final system = MemorySecretStore();
      final secrets = Secrets(store: system);
      await secrets.load(prefs, const ['k']);
      expect(secrets['k'], isNull);
      await secrets.write('k', 'v1');
      expect(secrets['k'], 'v1');
      expect(system.secrets['k'], 'v1');
      expect(prefs.getString('k'), isNull);

      // The next run finds it.
      final next = Secrets(store: system);
      await next.load(prefs, const ['k']);
      expect(next['k'], 'v1');

      await next.write('k', '');
      expect(next['k'], isNull);
      expect(system.secrets, isEmpty);
    },
  );

  test('a secret kept in plain text before is moved, then removed', () async {
    SharedPreferences.setMockInitialValues({'k': 'plain'});
    final prefs = await SharedPreferences.getInstance();
    final system = MemorySecretStore();
    final secrets = Secrets(store: system);
    await secrets.load(prefs, const ['k']);
    expect(secrets['k'], 'plain');
    expect(system.secrets['k'], 'plain');
    expect(prefs.getString('k'), isNull);
  });

  test('the store wins over an outdated plain copy', () async {
    SharedPreferences.setMockInitialValues({'k': 'old'});
    final prefs = await SharedPreferences.getInstance();
    final system = MemorySecretStore()..secrets['k'] = 'new';
    final secrets = Secrets(store: system);
    await secrets.load(prefs, const ['k']);
    expect(secrets['k'], 'new');
    expect(prefs.getString('k'), isNull);
  });

  test('writes land in the order they were made', () async {
    SharedPreferences.setMockInitialValues({});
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
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secrets = Secrets(store: const NoSecretStore());
      await secrets.load(prefs, const ['k']);
      await secrets.write('k', 'v');
      expect(secrets.unavailable, isTrue);
      expect(secrets['k'], 'v');
      expect(prefs.getString('k'), isNull);
    });

    test('a plain one of before is not lost, but not rewritten', () async {
      SharedPreferences.setMockInitialValues({'k': 'plain'});
      final prefs = await SharedPreferences.getInstance();
      final secrets = Secrets(store: const NoSecretStore());
      await secrets.load(prefs, const ['k']);
      expect(secrets['k'], 'plain');
      expect(prefs.getString('k'), 'plain');
      // Changed, it is kept in memory - the plain copy is outdated and goes.
      await secrets.write('k', 'new');
      expect(secrets['k'], 'new');
      expect(prefs.getString('k'), isNull);
    });

    test('a store lost on the way keeps the plain copy', () async {
      SharedPreferences.setMockInitialValues({'k': 'plain'});
      final prefs = await SharedPreferences.getInstance();
      final secrets = Secrets(store: _Flaky()..down = true);
      await secrets.load(prefs, const ['k']);
      expect(secrets['k'], 'plain');
      expect(prefs.getString('k'), 'plain');
    });
  });

  test('API keys, client secret and MCP token are secrets', () async {
    SharedPreferences.setMockInitialValues({
      'edsm.apiKey': 'edsm-key',
      'inara.apiKey': 'inara-key',
      'frontier.clientSecret': 'client-secret',
      'mcp.token': 'mcp-token',
    });
    final system = MemorySecretStore();
    Secrets.instance = Secrets(store: system);
    final settings = await EdnaAppSettings().initialize();
    final prefs = await SharedPreferences.getInstance();
    expect(settings.edsmApiKey, 'edsm-key');
    expect(settings.inaraApiKey, 'inara-key');
    expect(settings.frontierClientSecret, 'client-secret');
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
    expect(prefs.getKeys().intersection(settingsSecretKeys.toSet()), isEmpty);
  });

  test('the private key of the instance is a secret', () async {
    SharedPreferences.setMockInitialValues({});
    final system = MemorySecretStore();
    Secrets.instance = Secrets(store: system);
    final prefs = await SharedPreferences.getInstance();
    final trust = await EdnaTrust.separate(
      secrets: Secrets.instance,
    ).initialize(preferences: prefs);
    expect(system.secrets['network.identity'], contains('privateKey'));
    expect(prefs.getString('network.identity'), isNull);

    // The next run is the same instance.
    final again = await EdnaTrust.separate(
      secrets: Secrets.instance,
    ).initialize(preferences: prefs);
    expect(again.identity.id, trust.identity.id);
  });
}
