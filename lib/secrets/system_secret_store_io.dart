import 'dart:io' show Platform;

import 'credential_manager.dart';
import 'keychain.dart';
import 'secret_service.dart';
import 'secret_store.dart';
import 'system_secret_store_stub.dart' show UnavailableSecretStore;

SecretStore systemSecretStore() => Platform.isLinux
    ? SecretServiceStore()
    : Platform.isWindows
    ? CredentialManagerStore()
    : Platform.isMacOS
    ? const KeychainStore()
    : UnavailableSecretStore(Platform.operatingSystem);
