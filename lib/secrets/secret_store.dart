import 'system_secret_store_stub.dart'
    if (dart.library.io) 'system_secret_store_io.dart'
    as system;

/// Where E.D.N.A. keeps a secret - a login, a token - between runs: the
/// credential store of the operating system, never a file of its own.
///
/// Every method throws if the store cannot be reached; callers decide what
/// that means, see `Secrets`.
abstract interface class SecretStore {
  /// The secret kept under [key], `null` if there is none.
  Future<String?> read(String key);

  /// Keeps [value] under [key], replacing what was kept there.
  Future<void> write(String key, String value);

  /// Forgets the secret kept under [key], if there is one.
  Future<void> delete(String key);
}

/// The credential store of this system: the Keychain on macOS, the Secret
/// Service (GNOME Keyring, KWallet, KeePassXC) on Linux, the Credential
/// Manager on Windows. One which throws on every call where there is none.
SecretStore systemSecretStore() => system.systemSecretStore();

/// The name E.D.N.A. files its secrets under in the stores of the systems.
const ednaSecretsService = 'com.cathive.edna';

/// Thrown where no credential store can be reached.
class SecretStoreUnavailable implements Exception {
  const SecretStoreUnavailable(this.reason);

  final String reason;

  @override
  String toString() => 'No credential store: $reason';
}
