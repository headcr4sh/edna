import 'package:edna/secrets/secret_store.dart';

/// A credential store of the test: what is kept, in [secrets].
class MemorySecretStore implements SecretStore {
  final Map<String, String> secrets = {};

  @override
  Future<String?> read(final String key) async => secrets[key];

  @override
  Future<void> write(final String key, final String value) async =>
      secrets[key] = value;

  @override
  Future<void> delete(final String key) async => secrets.remove(key);
}

/// A system without a credential store, e.g. Linux without a keyring.
class NoSecretStore implements SecretStore {
  const NoSecretStore();

  @override
  Future<String?> read(final String key) =>
      throw const SecretStoreUnavailable('none in this test');

  @override
  Future<void> write(final String key, final String value) =>
      throw const SecretStoreUnavailable('none in this test');

  @override
  Future<void> delete(final String key) =>
      throw const SecretStoreUnavailable('none in this test');
}
