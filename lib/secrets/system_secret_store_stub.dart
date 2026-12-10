import 'secret_store.dart';

/// The browser keeps no secrets of E.D.N.A.: a web client never logs in
/// anywhere but at its server.
SecretStore systemSecretStore() => const UnavailableSecretStore('a browser');

/// A system without a credential store E.D.N.A. can use.
class UnavailableSecretStore implements SecretStore {
  const UnavailableSecretStore(this.system);

  final String system;

  Never _fail() => throw SecretStoreUnavailable('none on $system');

  @override
  Future<String?> read(final String key) async => _fail();

  @override
  Future<void> write(final String key, final String value) async => _fail();

  @override
  Future<void> delete(final String key) async => _fail();
}
