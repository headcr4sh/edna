import 'dart:convert' show utf8;
import 'dart:io' show Directory;
import 'dart:typed_data' show Uint8List;

import 'package:dbus/dbus.dart';
import 'package:edna/secrets/secret_service.dart';
import 'package:edna/secrets/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';

const _root = '/org/freedesktop/secrets';

/// A Secret Service as the specification describes it, on a bus of the test:
/// one collection, encrypted sessions if [dh], locked if [locked] - its
/// prompt then unlocks it, or is dismissed if [dismiss].
class _FakeSecretService {
  _FakeSecretService(this.bus, {this.dh = true, this.locked = false});

  final DBusClient bus;
  final bool dh;
  bool locked;
  bool dismiss = false;

  /// What the store saw: the secrets kept, by their `key` attribute.
  final Map<String, String> secrets = {};
  final Map<String, Map<String, String>> attributes = {};
  final List<String> algorithms = [];
  int prompts = 0;
  var _next = 0;
  final Map<String, Uint8List?> _sessionKeys = {};

  final DBusObjectPath collection = DBusObjectPath('$_root/collection/login');

  Future<void> start() async {
    await bus.requestName('org.freedesktop.secrets');
    await bus.registerObject(_Handler(DBusObjectPath(_root), _service));
    await bus.registerObject(_Handler(collection, _collection));
  }

  DBusObjectPath _itemOf(final String key) =>
      DBusObjectPath('${collection.value}/${key.replaceAll('.', '_')}');

  Future<DBusMethodResponse> _service(final DBusMethodCall call) async {
    switch (call.name) {
      case 'OpenSession':
        final algorithm = call.values[0].asString();
        algorithms.add(algorithm);
        final path = DBusObjectPath('$_root/session/s${_next++}');
        await bus.registerObject(
          _Handler(path, (_) async => DBusMethodSuccessResponse()),
        );
        if (algorithm == 'plain') {
          _sessionKeys[path.value] = null;
          return DBusMethodSuccessResponse([
            const DBusVariant(DBusString('')),
            path,
          ]);
        }
        if (!dh || algorithm != SecretServiceStore.dhAlgorithm) {
          return DBusMethodErrorResponse.notSupported();
        }
        final theirs = call.values[1].asVariant().asByteArray().fold(
          BigInt.zero,
          (n, b) => (n << 8) | BigInt.from(b),
        );
        final y = BigInt.from(123456789) << 300;
        _sessionKeys[path.value] = aesKeyOf(theirs.modPow(y, dhPrime));
        return DBusMethodSuccessResponse([
          DBusVariant(
            DBusArray.byte(bigIntBytes(dhGenerator.modPow(y, dhPrime))),
          ),
          path,
        ]);
      case 'SearchItems':
        final wanted = {
          for (final e in call.values[0].asDict().entries)
            e.key.asString(): e.value.asString(),
        };
        final found = [
          for (final e in attributes.entries)
            if (wanted.entries.every((w) => e.value[w.key] == w.value))
              _itemOf(e.key),
        ];
        return DBusMethodSuccessResponse([
          DBusArray.objectPath(locked ? const [] : found),
          DBusArray.objectPath(locked ? found : const []),
        ]);
      case 'Unlock':
        final objects = call.values[0].asObjectPathArray().toList();
        if (!locked) {
          return DBusMethodSuccessResponse([
            DBusArray.objectPath(objects),
            DBusObjectPath('/'),
          ]);
        }
        final prompt = DBusObjectPath('$_root/prompt/p${_next++}');
        late final _Handler handler;
        handler = _Handler(prompt, (call) async {
          prompts++;
          if (!dismiss) locked = false;
          await handler
              .emitSignal('org.freedesktop.Secret.Prompt', 'Completed', [
                DBusBoolean(dismiss),
                DBusVariant(DBusArray.objectPath(dismiss ? const [] : objects)),
              ]);
          return DBusMethodSuccessResponse();
        });
        await bus.registerObject(handler);
        return DBusMethodSuccessResponse([
          DBusArray.objectPath(const []),
          prompt,
        ]);
      case 'ReadAlias':
        return DBusMethodSuccessResponse([collection]);
    }
    return DBusMethodErrorResponse.unknownMethod();
  }

  Future<DBusMethodResponse> _collection(final DBusMethodCall call) async {
    if (call.name != 'CreateItem') {
      return DBusMethodErrorResponse.unknownMethod();
    }
    if (locked) {
      return DBusMethodErrorResponse('org.freedesktop.Secret.Error.IsLocked');
    }
    final props = call.values[0].asStringVariantDict();
    final attrs = {
      for (final e
          in props['org.freedesktop.Secret.Item.Attributes']!.asDict().entries)
        e.key.asString(): e.value.asString(),
    };
    final key = attrs['key']!;
    final secret = call.values[1].asStruct();
    final sessionKey = _sessionKeys[secret[0].asObjectPath().value];
    final value = Uint8List.fromList(secret[2].asByteArray().toList());
    final plain = sessionKey == null
        ? value
        : aesCbc(
            false,
            sessionKey,
            Uint8List.fromList(secret[1].asByteArray().toList()),
            value,
          );
    secrets[key] = utf8.decode(plain);
    if (!attributes.containsKey(key)) {
      await bus.registerObject(_Handler(_itemOf(key), (c) => _item(key, c)));
    }
    attributes[key] = attrs;
    return DBusMethodSuccessResponse([_itemOf(key), DBusObjectPath('/')]);
  }

  Future<DBusMethodResponse> _item(
    final String key,
    final DBusMethodCall call,
  ) async {
    if (!attributes.containsKey(key)) {
      return DBusMethodErrorResponse.unknownObject();
    }
    switch (call.name) {
      case 'GetSecret':
        final session = call.values[0].asObjectPath();
        final sessionKey = _sessionKeys[session.value];
        final plain = Uint8List.fromList(utf8.encode(secrets[key]!));
        final iv = Uint8List(16)..[0] = 7;
        return DBusMethodSuccessResponse([
          DBusStruct([
            session,
            DBusArray.byte(sessionKey == null ? const [] : iv),
            DBusArray.byte(
              sessionKey == null ? plain : aesCbc(true, sessionKey, iv, plain),
            ),
            const DBusString('text/plain'),
          ]),
        ]);
      case 'Delete':
        secrets.remove(key);
        attributes.remove(key);
        return DBusMethodSuccessResponse([DBusObjectPath('/')]);
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

class _Handler extends DBusObject {
  _Handler(super.path, this.handle);

  final Future<DBusMethodResponse> Function(DBusMethodCall) handle;

  @override
  Future<DBusMethodResponse> handleMethodCall(final DBusMethodCall call) =>
      handle(call);
}

void main() {
  late Directory directory;
  late DBusServer server;
  late DBusAddress address;
  late DBusClient serviceBus;

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('edna_secret_service');
    server = DBusServer();
    address = await server.listenAddress(DBusAddress.unix(dir: directory));
    serviceBus = DBusClient(address);
  });

  tearDown(() async {
    await serviceBus.close();
    await server.close();
    directory.deleteSync(recursive: true);
  });

  Future<(_FakeSecretService, SecretServiceStore)> start({
    final bool dh = true,
    final bool locked = false,
  }) async {
    final fake = _FakeSecretService(serviceBus, dh: dh, locked: locked);
    await fake.start();
    return (fake, SecretServiceStore(bus: () => DBusClient(address)));
  }

  test('a secret is kept, found again, replaced and deleted', () async {
    final (fake, store) = await start();
    expect(await store.read('frontier.session'), isNull);
    await store.write('frontier.session', '{"refreshToken":"rt-1"}');
    expect(fake.secrets['frontier.session'], '{"refreshToken":"rt-1"}');
    expect(fake.attributes['frontier.session'], {
      'xdg:schema': ednaSecretsService,
      'key': 'frontier.session',
    });
    expect(await store.read('frontier.session'), '{"refreshToken":"rt-1"}');

    await store.write('frontier.session', 'rt-2 ✓');
    expect(await store.read('frontier.session'), 'rt-2 ✓');

    await store.delete('frontier.session');
    expect(fake.secrets, isEmpty);
    expect(await store.read('frontier.session'), isNull);
  });

  test('secrets travel encrypted where the service can', () async {
    final (fake, store) = await start();
    await store.write('k', 'secret');
    expect(fake.algorithms, everyElement(SecretServiceStore.dhAlgorithm));
  });

  test('plain only where the service offers nothing else', () async {
    final (fake, store) = await start(dh: false);
    await store.write('k', 'secret');
    expect(await store.read('k'), 'secret');
    expect(fake.algorithms, containsAll(['plain']));
  });

  test('a locked keyring is unlocked through its prompt', () async {
    final (fake, store) = await start(locked: true);
    await store.write('k', 'secret');
    expect(fake.prompts, 1);
    fake.locked = true;
    expect(await store.read('k'), 'secret');
    expect(fake.prompts, 2);
  });

  test('a prompt dismissed leaves the store unavailable', () async {
    final (fake, store) = await start(locked: true);
    fake.dismiss = true;
    await expectLater(
      store.write('k', 'secret'),
      throwsA(isA<SecretStoreUnavailable>()),
    );
    expect(fake.secrets, isEmpty);
  });

  test('no Secret Service on the bus: unavailable', () async {
    final store = SecretServiceStore(bus: () => DBusClient(address));
    await expectLater(store.read('k'), throwsA(isA<SecretStoreUnavailable>()));
  });
}
