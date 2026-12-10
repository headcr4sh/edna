import 'dart:async' show TimeoutException;
import 'dart:convert' show utf8;
import 'dart:math' show Random;
import 'dart:typed_data' show Uint8List;

import 'package:dbus/dbus.dart';
import 'package:pointycastle/export.dart'
    show
        AESEngine,
        CBCBlockCipher,
        HKDFKeyDerivator,
        HkdfParameters,
        KeyParameter,
        PKCS7Padding,
        PaddedBlockCipherImpl,
        PaddedBlockCipherParameters,
        ParametersWithIV,
        SHA256Digest;

import 'secret_store.dart';

/// The freedesktop Secret Service - GNOME Keyring, KWallet, KeePassXC - over
/// D-Bus, as <https://specifications.freedesktop.org/secret-service-spec/>
/// describes it, without libsecret.
///
/// Secrets go into the default collection (the "login" keyring), found by
/// the attributes `xdg:schema` = [ednaSecretsService] and `key`. They travel
/// over the bus encrypted (`dh-ietf1024-sha256-aes128-cbc-pkcs7`), plain only
/// where the service offers nothing else. A locked collection is unlocked the
/// way the service asks the player to, see [_prompt].
class SecretServiceStore implements SecretStore {
  SecretServiceStore({final DBusClient Function()? bus})
    : _bus = bus ?? DBusClient.session;

  final DBusClient Function() _bus;

  static const _name = 'org.freedesktop.secrets';
  static const _service = 'org.freedesktop.Secret.Service';
  static const _collection = 'org.freedesktop.Secret.Collection';
  static const _item = 'org.freedesktop.Secret.Item';
  static const dhAlgorithm = 'dh-ietf1024-sha256-aes128-cbc-pkcs7';

  /// How long the player has to answer a prompt to unlock the keyring.
  static const promptTimeout = Duration(minutes: 5);

  static DBusDict _attributes(final String key) =>
      DBusDict(DBusSignature('s'), DBusSignature('s'), {
        const DBusString('xdg:schema'): const DBusString(ednaSecretsService),
        const DBusString('key'): DBusString(key),
      });

  @override
  Future<String?> read(final String key) => _withSession((s) async {
    final items = await s.unlocked(await s.search(key));
    if (items.isEmpty) return null;
    final reply = await s.object(items.first).callMethod(_item, 'GetSecret', [
      s.path,
    ], replySignature: DBusSignature('(oayays)'));
    return utf8.decode(s.decrypt(reply.values.single.asStruct()));
  });

  @override
  Future<void> write(final String key, final String value) => _withSession((
    s,
  ) async {
    final collection = await s.defaultCollection();
    await s.unlocked([collection]);
    final reply = await s.object(collection).callMethod(
      _collection,
      'CreateItem',
      [
        DBusDict.stringVariant({
          'org.freedesktop.Secret.Item.Label': DBusString('E.D.N.A. ($key)'),
          'org.freedesktop.Secret.Item.Attributes': _attributes(key),
        }),
        s.encrypt(utf8.encode(value)),
        const DBusBoolean(true),
      ],
      replySignature: DBusSignature('oo'),
    );
    await s.prompt(reply.values[1].asObjectPath());
  });

  @override
  Future<void> delete(final String key) => _withSession((s) async {
    for (final item in await s.search(key)) {
      final reply = await s
          .object(item)
          .callMethod(
            _item,
            'Delete',
            const [],
            replySignature: DBusSignature('o'),
          );
      await s.prompt(reply.values.single.asObjectPath());
    }
  });

  Future<T> _withSession<T>(final Future<T> Function(_Session) action) async {
    final DBusClient client;
    try {
      client = _bus();
    } on Object catch (error) {
      throw SecretStoreUnavailable('no session bus: $error');
    }
    try {
      final session = await _Session.open(client);
      try {
        return await action(session);
      } finally {
        await session.close();
      }
    } on DBusServiceUnknownException {
      throw const SecretStoreUnavailable(
        'no Secret Service (GNOME Keyring, KWallet, KeePassXC) runs',
      );
    } on DBusMethodResponseException catch (error) {
      throw SecretStoreUnavailable('the Secret Service refused: $error');
    } finally {
      await client.close();
    }
  }
}

/// One session with the Secret Service, and the key secrets travel under.
class _Session {
  _Session(this.client, this.path, this._key);

  final DBusClient client;
  final DBusObjectPath path;

  /// The AES key of an encrypted session, `null` for a plain one.
  final Uint8List? _key;

  static final _random = Random.secure();

  DBusRemoteObject object(final DBusObjectPath path) =>
      DBusRemoteObject(client, name: SecretServiceStore._name, path: path);

  DBusRemoteObject get service =>
      object(DBusObjectPath('/org/freedesktop/secrets'));

  static Future<_Session> open(final DBusClient client) async {
    final probe = _Session(client, DBusObjectPath('/'), null);
    final x = _randomBigInt(1024);
    final ours = dhGenerator.modPow(x, dhPrime);
    try {
      final reply = await probe.service
          .callMethod(SecretServiceStore._service, 'OpenSession', [
            const DBusString(SecretServiceStore.dhAlgorithm),
            DBusVariant(DBusArray.byte(bigIntBytes(ours))),
          ], replySignature: DBusSignature('vo'));
      final theirs = _bigIntOf(reply.values[0].asVariant().asByteArray());
      return _Session(
        client,
        reply.values[1].asObjectPath(),
        aesKeyOf(theirs.modPow(x, dhPrime)),
      );
    } on DBusNotSupportedException {
      final reply = await probe.service.callMethod(
        SecretServiceStore._service,
        'OpenSession',
        [const DBusString('plain'), const DBusVariant(DBusString(''))],
        replySignature: DBusSignature('vo'),
      );
      return _Session(client, reply.values[1].asObjectPath(), null);
    }
  }

  Future<void> close() async {
    try {
      await object(path).callMethod(
        'org.freedesktop.Secret.Session',
        'Close',
        const [],
        replySignature: DBusSignature(''),
      );
    } on Object {
      // Closed with the connection anyway.
    }
  }

  /// The items of [key], unlocked or not.
  Future<List<DBusObjectPath>> search(final String key) async {
    final reply = await service.callMethod(
      SecretServiceStore._service,
      'SearchItems',
      [SecretServiceStore._attributes(key)],
      replySignature: DBusSignature('aoao'),
    );
    return [
      ...reply.values[0].asObjectPathArray(),
      ...reply.values[1].asObjectPathArray(),
    ];
  }

  /// [objects], unlocked - asking the player if the service wants to.
  Future<List<DBusObjectPath>> unlocked(
    final List<DBusObjectPath> objects,
  ) async {
    if (objects.isEmpty) return objects;
    final reply = await service.callMethod(
      SecretServiceStore._service,
      'Unlock',
      [DBusArray.objectPath(objects)],
      replySignature: DBusSignature('aoo'),
    );
    final now = reply.values[0].asObjectPathArray().toList();
    final later = await prompt(reply.values[1].asObjectPath());
    return [...now, ...?later?.asObjectPathArray()];
  }

  /// The collection secrets go to: the one of the alias `default`, made if
  /// there is none.
  Future<DBusObjectPath> defaultCollection() async {
    final alias = await service.callMethod(
      SecretServiceStore._service,
      'ReadAlias',
      [const DBusString('default')],
      replySignature: DBusSignature('o'),
    );
    final found = alias.values.single.asObjectPath();
    if (found.value != '/') return found;
    final made = await service.callMethod(
      SecretServiceStore._service,
      'CreateCollection',
      [
        DBusDict.stringVariant({
          'org.freedesktop.Secret.Collection.Label': const DBusString('Login'),
        }),
        const DBusString('default'),
      ],
      replySignature: DBusSignature('oo'),
    );
    final collection = made.values[0].asObjectPath();
    if (collection.value != '/') return collection;
    final result = await prompt(made.values[1].asObjectPath());
    if (result == null) {
      throw const SecretStoreUnavailable('no keyring could be made');
    }
    return result.asObjectPath();
  }

  /// Shows the prompt at [path] - the service asks the player, e.g. for the
  /// password of their keyring - and waits for its answer: `null` if there
  /// is no prompt (`/`). Throws if the player dismissed it.
  Future<DBusValue?> prompt(final DBusObjectPath path) async {
    if (path.value == '/') return null;
    final prompt = object(path);
    final completed = DBusRemoteObjectSignalStream(
      object: prompt,
      interface: 'org.freedesktop.Secret.Prompt',
      name: 'Completed',
      signature: DBusSignature('bv'),
    ).first;
    await prompt.callMethod('org.freedesktop.Secret.Prompt', 'Prompt', [
      const DBusString(''),
    ], replySignature: DBusSignature(''));
    final DBusSignal signal;
    try {
      signal = await completed.timeout(SecretServiceStore.promptTimeout);
    } on TimeoutException {
      throw const SecretStoreUnavailable('the keyring was not unlocked');
    }
    if (signal.values[0].asBoolean()) {
      throw const SecretStoreUnavailable('the keyring was not unlocked');
    }
    return signal.values[1].asVariant();
  }

  /// A secret as the service takes it: `(session, parameters, value,
  /// content type)`.
  DBusStruct encrypt(final List<int> plain) {
    final key = _key;
    if (key == null) {
      return DBusStruct([
        path,
        DBusArray.byte(const []),
        DBusArray.byte(plain),
        const DBusString('text/plain; charset=utf8'),
      ]);
    }
    final iv = Uint8List.fromList(
      List<int>.generate(16, (_) => _random.nextInt(256)),
    );
    return DBusStruct([
      path,
      DBusArray.byte(iv),
      DBusArray.byte(aesCbc(true, key, iv, Uint8List.fromList(plain))),
      const DBusString('text/plain; charset=utf8'),
    ]);
  }

  /// The value of a secret the service gave, see [encrypt].
  Uint8List decrypt(final List<DBusValue> secret) {
    final value = Uint8List.fromList(secret[2].asByteArray().toList());
    final key = _key;
    if (key == null) return value;
    final iv = Uint8List.fromList(secret[1].asByteArray().toList());
    return aesCbc(false, key, iv, value);
  }
}

/// The 1024-bit MODP group of RFC 2409 ("Second Oakley Group"), which the
/// algorithm [SecretServiceStore.dhAlgorithm] names.
final BigInt dhPrime = BigInt.parse(
  'FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD1'
  '29024E088A67CC74020BBEA63B139B22514A08798E3404DD'
  'EF9519B3CD3A431B302B0A6DF25F14374FE1356D6D51C245'
  'E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7ED'
  'EE386BFB5A899FA5AE9F24117C4B1FE649286651ECE65381'
  'FFFFFFFFFFFFFFFF',
  radix: 16,
);
final BigInt dhGenerator = BigInt.two;

/// [n] big-endian, as long as [dhPrime] (128 bytes).
Uint8List bigIntBytes(final BigInt n) {
  final out = Uint8List(128);
  var rest = n;
  for (var i = out.length - 1; i >= 0 && rest > BigInt.zero; i--) {
    out[i] = (rest & BigInt.from(0xff)).toInt();
    rest >>= 8;
  }
  return out;
}

BigInt _bigIntOf(final Iterable<int> bytes) =>
    bytes.fold(BigInt.zero, (n, b) => (n << 8) | BigInt.from(b));

BigInt _randomBigInt(final int bits) => _bigIntOf(
  List<int>.generate(bits ~/ 8, (_) => _Session._random.nextInt(256)),
);

/// The AES-128 key both sides derive from the shared secret of the key
/// exchange: HKDF with SHA-256, no salt, no info - as libsecret and GNOME
/// Keyring do.
Uint8List aesKeyOf(final BigInt shared) {
  final hkdf = HKDFKeyDerivator(SHA256Digest())
    ..init(HkdfParameters(bigIntBytes(shared), 16, null, Uint8List(0)));
  return hkdf.process(Uint8List(0));
}

/// AES-128-CBC with PKCS#7 padding.
Uint8List aesCbc(
  final bool encrypt,
  final Uint8List key,
  final Uint8List iv,
  final Uint8List data,
) {
  final cipher =
      PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))..init(
        encrypt,
        PaddedBlockCipherParameters(
          ParametersWithIV(KeyParameter(key), iv),
          null,
        ),
      );
  return cipher.process(data);
}
