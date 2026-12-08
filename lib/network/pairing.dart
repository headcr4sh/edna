import 'package:edna/network/device_os.dart'
    show ednaOperatingSystem, normalizeOperatingSystem;
import 'package:edna/l10n/tr.dart';
import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:io'
    show
        ContentType,
        HandshakeException,
        HttpClient,
        HttpException,
        HttpStatus,
        WebSocketException;
import 'dart:math' show Random;

import 'package:crypto/crypto.dart' show Hmac, sha256;
import 'package:edna/network/identity.dart';
import 'package:edna/network/trust.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

/// What a client could not do with the server it is configured for, in words
/// for the player; `null` while all is well. Set by the connection of the
/// client, shown where the state of the server would be, see
/// `WebsocketPlayerJournalEventRecordSource`.
/// How far the connection of this client to its server has come.
enum ServerLinkState { connecting, connected, failed }

/// The state of the connection to the server this instance follows, `null`
/// while it follows none.
final ValueNotifier<ServerLinkState?> serverLinkState =
    ValueNotifier<ServerLinkState?>(null);

final ValueNotifier<String?> serverConnectionIssue = ValueNotifier<String?>(
  null,
);

/// The words for [serverConnectionIssue] if [error] means that the server does
/// not accept this device - because it unpaired it, or restarted without
/// knowing it - or that this device does not accept the server any more.
/// `null` for errors which are just a server that cannot be reached.
String? pairingIssueOf(final Object error) {
  final text = error.toString();
  if (error is HandshakeException && text.contains('CERTIFICATE_VERIFY')) {
    return tr(
      'The server presented a different certificate than the one this '
      'device was paired with. Forget the server in the preferences and pair '
      'again, if you trust it.',
    );
  }
  if (error is WebSocketException ||
      error is HandshakeException ||
      (error is HttpException && text.contains('reset'))) {
    return tr(
      'The server refused this device. It may have unpaired it. Pair '
      'again: put the server into pairing mode (preferences, Paired '
      'Devices), then forget the server here and pair with it anew.',
    );
  }
  return null;
}

/// The path on which a server accepts pairing requests, see [pairWithServer].
const String pairingPath = '/pair';

/// The scheme of the URL a server shows as QR code while in pairing mode.
const String pairingUrlScheme = 'edna';

/// How many wrong codes a server accepts before it ends the pairing mode.
const int maxPairingAttempts = 5;

/// How long a server stays in pairing mode.
const Duration pairingDuration = Duration(minutes: 5);

/// A six digit code, as the server shows it to the player in pairing mode.
String generatePairingCode([final Random? random]) {
  final r = random ?? Random.secure();
  return r.nextInt(1000000).toString().padLeft(6, '0');
}

/// What a client sends to prove it knows the pairing [code], without sending
/// the code: the proof covers both certificates, so a host in the middle
/// presenting a certificate of its own cannot pass it on to the real server.
String pairingProof({
  required final String code,
  required final String role,
  required final String clientFingerprint,
  required final String serverFingerprint,
}) {
  final hmac = Hmac(sha256, utf8.encode(code));
  return hmac
      .convert(
        utf8.encode('edna-pair-v1|$role|$clientFingerprint|$serverFingerprint'),
      )
      .toString();
}

/// Compares in constant time.
bool constantTimeEquals(final String a, final String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

/// What a QR code or a link of a server in pairing mode says:
/// `edna://pair?host=…&port=…&code=…&id=…&fp=…&name=…`.
final class PairingUrl {
  const PairingUrl({
    required this.hosts,
    required this.port,
    required this.code,
    required this.serverId,
    required this.serverFingerprint,
    required this.serverName,
  });

  /// The addresses the server can be reached at, best first.
  final List<String> hosts;
  final int port;
  final String code;
  final String serverId;

  /// The fingerprint of the certificate of the server, so that clients which
  /// scanned the QR code know exactly whom they pair with.
  final String serverFingerprint;
  final String serverName;

  Uri toUri() => Uri(
    scheme: pairingUrlScheme,
    host: 'pair',
    queryParameters: {
      'host': hosts,
      'port': '$port',
      'code': code,
      'id': serverId,
      'fp': serverFingerprint,
      'name': serverName,
    },
  );

  @override
  String toString() => toUri().toString();

  /// Reads [text], `null` if it is not the URL of a server in pairing mode.
  static PairingUrl? tryParse(final String text) {
    final Uri uri;
    try {
      uri = Uri.parse(text.trim());
    } on FormatException {
      return null;
    }
    if (uri.scheme != pairingUrlScheme || uri.host != 'pair') return null;
    final q = uri.queryParametersAll;
    final hosts = q['host'] ?? const <String>[];
    final port = int.tryParse(q['port']?.first ?? '');
    final code = q['code']?.first;
    final id = q['id']?.first;
    final fp = q['fp']?.first;
    if (hosts.isEmpty ||
        port == null ||
        code == null ||
        !RegExp(r'^\d{6}$').hasMatch(code) ||
        id == null ||
        fp == null) {
      return null;
    }
    return PairingUrl(
      hosts: hosts,
      port: port,
      code: code,
      serverId: id,
      serverFingerprint: fp,
      serverName: q['name']?.first ?? 'E.D.N.A.',
    );
  }
}

/// Thrown when pairing did not work, with something a player can read.
class PairingException implements Exception {
  PairingException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// An HTTP client presenting [identity] as client certificate - none while
/// pairing, since the server does not know the certificate yet and drops
/// connections presenting an unknown one - which only accepts the
/// certificate of the server whose fingerprint is [pinnedFingerprint].
///
/// Without [pinnedFingerprint] every certificate is accepted but remembered
/// in [seenFingerprint], to be pinned or rejected by the caller afterwards.
class PinnedClient {
  PinnedClient(final EdnaIdentity? identity, {this.pinnedFingerprint})
    : client = HttpClient(context: identity?.securityContext()) {
    client.badCertificateCallback = (final certificate, _, _) {
      final fingerprint = fingerprintOfDer(certificate.der);
      seenFingerprint = fingerprint;
      return pinnedFingerprint == null || pinnedFingerprint == fingerprint;
    };
  }

  final String? pinnedFingerprint;
  final HttpClient client;

  /// The fingerprint of the certificate the server presented last.
  String? seenFingerprint;
}

/// Pairs this instance, as a client, with the server at [host]:[port] by
/// the pairing [code] it displays. On success the server is remembered in
/// [trust] and returned.
///
/// With [expectedFingerprint] - known from a scanned QR code - the server
/// has to present exactly that certificate. Without it, the certificate the
/// server presents is trusted on first use, but only if the server proves
/// to know [code] for exactly that certificate.
Future<PairedPeer> pairWithServer({
  required final EdnaTrust trust,
  required final String host,
  required final int port,
  required final String code,
  final String? expectedFingerprint,
}) async {
  final identity = trust.identity;
  final pinned = PinnedClient(null, pinnedFingerprint: expectedFingerprint);
  try {
    final uri = Uri(scheme: 'https', host: host, port: port, path: pairingPath);
    final Map<String, Object?> answer;
    try {
      final request = await pinned.client
          .postUrl(uri)
          .timeout(const Duration(seconds: 10));
      request.headers.contentType = ContentType.json;
      final serverFingerprintForProof = expectedFingerprint;
      // Without a pinned fingerprint the proof can only be made once the
      // certificate of the server is known, which is after the TLS handshake
      // the request above went through.
      final serverFp = serverFingerprintForProof ?? pinned.seenFingerprint;
      if (serverFp == null) {
        throw PairingException(tr('The server did not present a certificate.'));
      }
      request.write(
        jsonEncode({
          'id': identity.id,
          'name': trust.deviceName,
          'os': ednaOperatingSystem(),
          // The server has to know the certificate to accept it in the TLS
          // handshake of later connections, see `WebsocketServer`.
          'certificate': identity.certificatePem,
          'proof': pairingProof(
            code: code,
            role: 'client',
            clientFingerprint: identity.fingerprint,
            serverFingerprint: serverFp,
          ),
        }),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      final body = await utf8.decodeStream(response);
      if (response.statusCode == HttpStatus.forbidden) {
        throw PairingException(
          tr(
            'The server refused the pairing code. Is the server in pairing '
            'mode, and is the code still current?',
          ),
        );
      }
      if (response.statusCode != HttpStatus.ok) {
        throw PairingException(
          tr('The server answered {status} to the pairing request.', {
            'status': response.statusCode,
          }),
        );
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, Object?>) {
        throw PairingException(tr('The server sent something unexpected.'));
      }
      answer = decoded;
    } on PairingException {
      rethrow;
    } on Object catch (error) {
      throw PairingException(
        tr('Could not reach the server: {error}', {'error': error}),
      );
    }

    final serverFingerprint = pinned.seenFingerprint;
    final serverId = answer['id'];
    final serverName = answer['name'];
    final serverProof = answer['proof'];
    if (serverFingerprint == null ||
        serverId is! String ||
        serverName is! String ||
        serverProof is! String) {
      throw PairingException(tr('The server sent something unexpected.'));
    }
    final expectedProof = pairingProof(
      code: code,
      role: 'server',
      clientFingerprint: identity.fingerprint,
      serverFingerprint: serverFingerprint,
    );
    if (!constantTimeEquals(serverProof, expectedProof)) {
      throw PairingException(
        tr(
          'The server could not prove it knows the pairing code. '
          'Somebody might be listening in, pairing was cancelled.',
        ),
      );
    }
    final peer = PairedPeer(
      id: serverId,
      name: serverName,
      fingerprint: serverFingerprint,
      host: host,
      port: port,
      os: normalizeOperatingSystem(answer['os']),
    );
    await trust.rememberServer(peer);
    return peer;
  } finally {
    pinned.client.close(force: true);
  }
}
