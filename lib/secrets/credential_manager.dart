import 'dart:convert' show utf8;
import 'dart:ffi';
import 'dart:typed_data' show Uint8List;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:win32/win32.dart';

import 'secret_store.dart';

/// The Credential Manager of Windows (Control Panel > Credential Manager >
/// Windows Credentials): generic credentials named
/// `com.cathive.edna/<key>`, kept for the Windows user on this machine.
///
/// A credential holds [maxBlob] bytes at the most; a longer secret is kept
/// in pieces, `com.cathive.edna/<key>`, `…/<key>#1`, `…/<key>#2` and so on.
class CredentialManagerStore implements SecretStore {
  /// `CRED_MAX_CREDENTIAL_BLOB_SIZE`.
  static const maxBlob = 5 * 512;

  @override
  Future<String?> read(final String key) async {
    final bytes = <int>[];
    for (final target in targetsOf(key)) {
      final piece = _read(target);
      if (piece == null) break;
      bytes.addAll(piece);
    }
    return bytes.isEmpty ? null : utf8.decode(bytes);
  }

  @override
  Future<void> write(final String key, final String value) async {
    final bytes = utf8.encode(value);
    final targets = targetsOf(key).iterator;
    for (var at = 0; at < bytes.length || at == 0; at += maxBlob) {
      targets.moveNext();
      final end = at + maxBlob < bytes.length ? at + maxBlob : bytes.length;
      _write(targets.current, key, Uint8List.sublistView(bytes, at, end));
    }
    // Pieces of a longer secret kept before.
    while (targets.moveNext() && _delete(targets.current)) {}
  }

  @override
  Future<void> delete(final String key) async {
    for (final target in targetsOf(key)) {
      if (!_delete(target)) break;
    }
  }

  /// The names of the credentials of [key]: the first, then the further
  /// pieces of a long secret.
  @visibleForTesting
  static Iterable<String> targetsOf(final String key) sync* {
    yield '$ednaSecretsService/$key';
    for (var i = 1; ; i++) {
      yield '$ednaSecretsService/$key#$i';
    }
  }

  static Uint8List? _read(final String target) => using((arena) {
    final name = target.toNativeUtf16(allocator: arena);
    final found = arena<Pointer<CREDENTIAL>>();
    final result = CredRead(PCWSTR(name), CRED_TYPE_GENERIC, found);
    if (!result.value) {
      if (result.error == ERROR_NOT_FOUND) return null;
      throw SecretStoreUnavailable(
        'the Credential Manager could not read: error ${result.error}',
      );
    }
    try {
      final credential = found.value.ref;
      return Uint8List.fromList(
        credential.CredentialBlob.asTypedList(credential.CredentialBlobSize),
      );
    } finally {
      CredFree(found.value);
    }
  });

  static void _write(
    final String target,
    final String key,
    final Uint8List bytes,
  ) => using((arena) {
    final blob = arena<Uint8>(bytes.isEmpty ? 1 : bytes.length);
    blob.asTypedList(bytes.length).setAll(0, bytes);
    final credential = arena<CREDENTIAL>();
    credential.ref
      ..Type = CRED_TYPE_GENERIC
      ..TargetName = PWSTR(target.toNativeUtf16(allocator: arena))
      ..UserName = PWSTR(key.toNativeUtf16(allocator: arena))
      ..Comment = PWSTR('E.D.N.A.'.toNativeUtf16(allocator: arena))
      ..CredentialBlobSize = bytes.length
      ..CredentialBlob = blob
      ..Persist = CRED_PERSIST_LOCAL_MACHINE;
    final result = CredWrite(credential, 0);
    if (!result.value) {
      throw SecretStoreUnavailable(
        'the Credential Manager could not write: error ${result.error}',
      );
    }
  });

  /// Deletes [target]; `false` if there was none.
  static bool _delete(final String target) => using((arena) {
    final name = target.toNativeUtf16(allocator: arena);
    final result = CredDelete(PCWSTR(name), CRED_TYPE_GENERIC);
    if (result.value) return true;
    if (result.error == ERROR_NOT_FOUND) return false;
    throw SecretStoreUnavailable(
      'the Credential Manager could not delete: error ${result.error}',
    );
  });
}
