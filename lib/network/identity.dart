import 'package:edna/host_environment.dart' show HostEnvironment;
import 'dart:convert' show base64, utf8;
import 'dart:io' show SecurityContext;
import 'dart:isolate' show Isolate;
import 'dart:typed_data' show Uint8List;

import 'package:basic_utils/basic_utils.dart' show CryptoUtils, X509Utils;
import 'package:crypto/crypto.dart' show sha256;
import 'package:pointycastle/export.dart' show RSAPrivateKey, RSAPublicKey;
import 'package:uuid/uuid.dart' show Uuid;

/// Who an E.D.N.A. instance is: a unique id and a self-signed certificate
/// with its private key.
///
/// Created once, on the first launch, and reused afterwards, see `EdnaTrust`.
/// Servers present their certificate to clients, clients present theirs to
/// servers; neither is signed by anyone, instead each side remembers the
/// [fingerprint] of the certificates of the instances it was paired with.
final class EdnaIdentity {
  const EdnaIdentity({
    required this.id,
    required this.name,
    required this.certificatePem,
    required this.privateKeyPem,
  });

  /// The unique application id (a UUID) of this instance.
  final String id;

  /// What this instance is called to the instances it is paired with.
  final String name;

  final String certificatePem;
  final String privateKeyPem;

  /// The SHA-256 fingerprint of [certificatePem], see [fingerprintOfPem].
  String get fingerprint => fingerprintOfPem(certificatePem);

  /// A context presenting this identity to the other side of a connection:
  /// the certificate of a server, or the client certificate of a client.
  SecurityContext securityContext() => SecurityContext()
    ..useCertificateChainBytes(utf8.encode(certificatePem))
    ..usePrivateKeyBytes(utf8.encode(privateKeyPem));

  /// Creates a new identity with a fresh id and a fresh RSA key pair, which
  /// takes a moment and therefore does not block the calling isolate.
  static Future<EdnaIdentity> generate({final String? name}) {
    final id = const Uuid().v4();
    final instanceName = name ?? _defaultName();
    return Isolate.run(() => _generate(id, instanceName));
  }

  static String _defaultName() {
    try {
      return HostEnvironment.hostname();
    } on Object {
      return 'E.D.N.A.';
    }
  }

  static EdnaIdentity _generate(final String id, final String name) {
    final pair = CryptoUtils.generateRSAKeyPair(keySize: 2048);
    final privateKey = pair.privateKey as RSAPrivateKey;
    final publicKey = pair.publicKey as RSAPublicKey;
    // Besides the id the certificate is valid for the names a browser of the
    // player reaches the server by when Frontier sends them back to it, see
    // `FrontierAuth.redirectUri`.
    final subject = <String, String>{'CN': 'E.D.N.A. $id', 'O': 'E.D.N.A.'};
    final sans = <String>['localhost', '127.0.0.1', '::1'];
    final csr = X509Utils.generateRsaCsrPem(
      subject,
      privateKey,
      publicKey,
      san: sans,
    );
    final certificate = X509Utils.generateSelfSignedCertificate(
      privateKey,
      csr,
      // shortcut: basic_utils writes dates after 2049 wrongly, 20 years it is.
      7300,
      sans: sans,
      // Self-signed: each certificate is the trust anchor of the instance
      // which remembers it.
      cA: true,
    );
    return EdnaIdentity(
      id: id,
      name: name,
      certificatePem: certificate,
      privateKeyPem: CryptoUtils.encodeRSAPrivateKeyToPem(privateKey),
    );
  }
}

/// The lower case hex SHA-256 fingerprint of the certificate in [pem].
String fingerprintOfPem(final String pem) {
  final body = pem
      .replaceAll(RegExp(r'-----(BEGIN|END) CERTIFICATE-----'), '')
      .replaceAll(RegExp(r'\s'), '');
  return fingerprintOfDer(base64.decode(body));
}

/// The lower case hex SHA-256 fingerprint of the DER encoded certificate.
String fingerprintOfDer(final Uint8List der) => sha256.convert(der).toString();
