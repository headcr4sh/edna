import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/network/client_display.dart' show ClientDisplay;
import 'package:edna/network/device_name.dart';
import 'package:edna/network/device_os.dart' show normalizeOperatingSystem;
import 'package:edna/network/identity.dart';
import 'package:edna/secrets/secrets.dart' show Secrets;
import 'package:flutter/foundation.dart' show ChangeNotifier, visibleForTesting;
import 'package:edna/preferences.dart' show preferences;
import 'package:shared_preferences/shared_preferences.dart'
    show SharedPreferencesWithCache;

const _identityKey = 'network.identity';
const _pairedClientsKey = 'network.pairedClients';
const _pairedServersKey = 'network.pairedServers';
const _deviceNameKey = 'network.deviceName';

/// Every key [EdnaTrust] keeps in the preferences, see `preferences`; its
/// identity is a secret.
const trustPreferenceKeys = {
  _pairedClientsKey,
  _pairedServersKey,
  _deviceNameKey,
};

/// Another E.D.N.A. instance this instance was paired with.
final class PairedPeer {
  const PairedPeer({
    required this.id,
    required this.name,
    required this.fingerprint,
    this.host,
    this.port,
    this.certificatePem,
    this.os,
    this.display = ClientDisplay.standard,
  });

  /// The application id (UUID) of the peer.
  final String id;

  /// What the peer calls itself.
  final String name;

  /// The fingerprint of the certificate of the peer, which is what is trusted.
  final String fingerprint;

  /// Where a server was last reached, `null` for clients.
  final String? host;
  final int? port;

  /// The certificate of a client, which a server needs to accept it in the TLS
  /// handshake; `null` for servers, which are only recognized by [fingerprint].
  final String? certificatePem;

  /// The operating system of the peer, see `ednaOperatingSystem`; `null` if
  /// it never told (older versions).
  final String? os;

  /// What a client shows, as chosen on its server, see [ClientDisplay].
  final ClientDisplay display;

  PairedPeer withName(final String name, {final String? os}) => PairedPeer(
    id: id,
    name: name,
    fingerprint: fingerprint,
    host: host,
    port: port,
    certificatePem: certificatePem,
    os: os ?? this.os,
    display: display,
  );

  PairedPeer withEndpoint(final String host, final int port) => PairedPeer(
    id: id,
    name: name,
    fingerprint: fingerprint,
    host: host,
    port: port,
    certificatePem: certificatePem,
    os: os,
    display: display,
  );

  PairedPeer withDisplay(final ClientDisplay display) => PairedPeer(
    id: id,
    name: name,
    fingerprint: fingerprint,
    host: host,
    port: port,
    certificatePem: certificatePem,
    os: os,
    display: display,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'fingerprint': fingerprint,
    if (host != null) 'host': host,
    if (port != null) 'port': port,
    if (certificatePem != null) 'certificate': certificatePem,
    if (os != null) 'os': os,
    if (display != ClientDisplay.standard) 'display': display.toJson(),
  };

  static PairedPeer? tryFromJson(final Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final name = json['name'];
    final fingerprint = json['fingerprint'];
    if (id is! String || name is! String || fingerprint is! String) {
      return null;
    }
    final host = json['host'];
    final port = json['port'];
    return PairedPeer(
      id: id,
      name: name,
      fingerprint: fingerprint,
      host: host is String ? host : null,
      port: port is int ? port : null,
      certificatePem: json['certificate'] is String
          ? json['certificate'] as String
          : null,
      os: normalizeOperatingSystem(json['os']),
      display: ClientDisplay.fromJson(json['display']),
    );
  }
}

/// What this instance is and who it trusts: its own [EdnaIdentity], the
/// clients a server remembers and the servers a client remembers.
///
/// Trust is established once by pairing, see `WebsocketServer.startPairing`
/// and `pairWithServer`, and rests on certificate fingerprints afterwards:
/// a server only lets clients in whose fingerprint it remembers, and a client
/// only talks to servers whose fingerprint it remembers.
/// The identity holds the private key of this instance: it is kept in the
/// credential store of the system, see [Secrets], like every secret.
class EdnaTrust extends ChangeNotifier {
  static final EdnaTrust _instance = EdnaTrust._internal();

  factory EdnaTrust() => _instance;

  EdnaTrust._internal() : _ownSecrets = null;

  /// A trust store of its own, which tests use to act as a second instance:
  /// with [secrets] of its own, too, or it would share the identity.
  @visibleForTesting
  EdnaTrust.separate({required final Secrets secrets}) : _ownSecrets = secrets;

  final Secrets? _ownSecrets;
  Secrets get _secrets => _ownSecrets ?? Secrets.instance;

  SharedPreferencesWithCache? _preferences;
  EdnaIdentity? _identity;
  List<PairedPeer> _clients = const [];
  List<PairedPeer> _servers = const [];
  String? _chosenName;
  String _defaultName = 'E.D.N.A. device';

  /// Loads what was saved and creates the identity of this instance if this is
  /// the first launch. Safe to call again: the identity is never replaced.
  ///
  /// [store] stands in for the [preferences] of this instance: for tests
  /// which run two instances side by side.
  Future<EdnaTrust> initialize({
    final SharedPreferencesWithCache? store,
  }) async {
    final prefs = _preferences = store ?? await preferences();
    _clients = _readPeers(prefs.getString(_pairedClientsKey));
    _servers = _readPeers(prefs.getString(_pairedServersKey));
    _chosenName = normalizeDeviceName(prefs.getString(_deviceNameKey));
    _defaultName = await defaultDeviceName();
    final secrets = _secrets;
    await secrets.load(const [_identityKey]);
    _identity ??= _readIdentity(secrets[_identityKey]);
    if (_identity == null) {
      _identity = await EdnaIdentity.generate();
      await secrets.write(_identityKey, _writeIdentity(_identity!));
    }
    notifyListeners();
    return this;
  }

  /// This instance. Only available after [initialize].
  EdnaIdentity get identity {
    final identity = _identity;
    if (identity == null) {
      throw StateError('EdnaTrust.initialize has not completed yet.');
    }
    return identity;
  }

  /// What this device is called to the devices it is paired with: the name
  /// its player chose, see [renameDevice], else [defaultDeviceName].
  String get deviceName => _chosenName ?? _defaultName;

  /// Whether the player chose the name of this device.
  bool get hasChosenName => _chosenName != null;

  /// Names this device [name]; `null` or empty goes back to the default. The
  /// paired devices are told, see `WebsocketServer` and
  /// `WebsocketPlayerJournalEventRecordSource`.
  Future<void> renameDevice(final String? name) async {
    final normalized = normalizeDeviceName(name);
    if (normalized == _chosenName) return;
    _chosenName = normalized;
    final prefs = _preferences;
    if (prefs != null) {
      if (normalized == null) {
        await prefs.remove(_deviceNameKey);
      } else {
        await prefs.setString(_deviceNameKey, normalized);
      }
    }
    notifyListeners();
  }

  /// Takes over the new [name] - and operating system [os] - a paired device
  /// told: of the client with this certificate [fingerprint] (server side),
  /// or of the server (client side).
  Future<void> updatePeerName({
    required final String fingerprint,
    required final String name,
    required final bool isClient,
    final String? os,
  }) async {
    final normalized = normalizeDeviceName(name);
    if (normalized == null) return;
    final system = normalizeOperatingSystem(os);
    final list = isClient ? _clients : _servers;
    final index = list.indexWhere((final p) => p.fingerprint == fingerprint);
    if (index < 0) return;
    final peer = list[index];
    if (peer.name == normalized && (system == null || peer.os == system)) {
      return;
    }
    final renamed = peer.withName(normalized, os: system);
    final updated = [...list]..[index] = renamed;
    if (isClient) {
      _clients = updated;
    } else {
      _servers = updated;
    }
    await _save();
  }

  bool get isInitialized => _identity != null;

  /// The clients a server lets in.
  List<PairedPeer> get clients => List.unmodifiable(_clients);

  /// The servers a client talks to.
  List<PairedPeer> get servers => List.unmodifiable(_servers);

  PairedPeer? clientByFingerprint(final String fingerprint) {
    for (final client in _clients) {
      if (client.fingerprint == fingerprint) return client;
    }
    return null;
  }

  PairedPeer? serverById(final String id) {
    for (final server in _servers) {
      if (server.id == id) return server;
    }
    return null;
  }

  /// Remembers [client]; a client paired again replaces its old entry, but
  /// keeps showing what was chosen for it.
  Future<void> rememberClient(final PairedPeer client) async {
    final old = _clients.where((final c) => c.id == client.id).firstOrNull;
    _clients = [
      for (final c in _clients)
        if (c.id != client.id) c,
      old == null ? client : client.withDisplay(old.display),
    ];
    await _save();
  }

  /// Chooses what the client [id] shows, see [ClientDisplay]; the server
  /// tells it, see `WebsocketServer`.
  Future<void> setClientDisplay(
    final String id,
    final ClientDisplay display,
  ) async {
    _clients = [
      for (final c in _clients) c.id == id ? c.withDisplay(display) : c,
    ];
    await _save();
  }

  Future<void> forgetClient(final String id) async {
    _clients = [
      for (final c in _clients)
        if (c.id != id) c,
    ];
    await _save();
  }

  /// Remembers [server]; a server paired again replaces its old entry.
  Future<void> rememberServer(final PairedPeer server) async {
    _servers = [
      for (final s in _servers)
        if (s.id != server.id) s,
      server,
    ];
    await _save();
  }

  /// Remembers that the paired server [id] is now reached at [host]:[port];
  /// returns whether that changed anything.
  Future<bool> updateServerEndpoint(
    final String id,
    final String host,
    final int port,
  ) async {
    var changed = false;
    _servers = [
      for (final s in _servers)
        if (s.id == id && (s.host != host || s.port != port))
          () {
            changed = true;
            return s.withEndpoint(host, port);
          }()
        else
          s,
    ];
    if (changed) await _save();
    return changed;
  }

  Future<void> forgetServer(final String id) async {
    _servers = [
      for (final s in _servers)
        if (s.id != id) s,
    ];
    await _save();
  }

  Future<void> _save() async {
    final prefs = _preferences;
    if (prefs != null) {
      await prefs.setString(
        _pairedClientsKey,
        jsonEncode([for (final c in _clients) c.toJson()]),
      );
      await prefs.setString(
        _pairedServersKey,
        jsonEncode([for (final s in _servers) s.toJson()]),
      );
    }
    notifyListeners();
  }

  static List<PairedPeer> _readPeers(final String? json) {
    if (json == null) return const [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return const [];
      return [for (final entry in decoded) ?PairedPeer.tryFromJson(entry)];
    } on FormatException {
      return const [];
    }
  }

  static EdnaIdentity? _readIdentity(final String? json) {
    if (json == null) return null;
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map<String, Object?>) return null;
      final id = decoded['id'];
      final name = decoded['name'];
      final cert = decoded['certificate'];
      final key = decoded['privateKey'];
      if (id is! String ||
          name is! String ||
          cert is! String ||
          key is! String) {
        return null;
      }
      return EdnaIdentity(
        id: id,
        name: name,
        certificatePem: cert,
        privateKeyPem: key,
      );
    } on FormatException {
      return null;
    }
  }

  static String _writeIdentity(final EdnaIdentity identity) => jsonEncode({
    'id': identity.id,
    'name': identity.name,
    'certificate': identity.certificatePem,
    'privateKey': identity.privateKeyPem,
  });
}
