import 'package:flutter/services.dart' show MethodChannel, PlatformException;

import 'secret_store.dart';

/// The login keychain of macOS, through the runner of the app
/// (`macos/Runner/MainFlutterWindow.swift`): generic passwords of the service
/// [ednaSecretsService], one account per key.
class KeychainStore implements SecretStore {
  const KeychainStore();

  static const _channel = MethodChannel('edna/keychain');

  Future<T?> _call<T>(
    final String method,
    final Map<String, String> args,
  ) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (error) {
      throw SecretStoreUnavailable('the Keychain: ${error.message}');
    }
  }

  @override
  Future<String?> read(final String key) => _call<String>('read', {'key': key});

  @override
  Future<void> write(final String key, final String value) =>
      _call<void>('write', {'key': key, 'value': value});

  @override
  Future<void> delete(final String key) => _call<void>('delete', {'key': key});
}
