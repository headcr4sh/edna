import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/network/identity.dart'
    show fingerprintOfDer, fingerprintOfPem;
import 'package:edna/network/pairing.dart';
import 'package:edna/network/trust.dart';
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/version.dart' show ednaVersion;
import 'package:edna/network/protocol.dart'
    show
        AuthRequest,
        AuthRequestMessage,
        AuthStateMessage,
        DeviceNameMessage,
        GameStateMessage,
        KeyPressMessage,
        Protocol;

/// Triggers an action for the player, e.g. on behalf of a connected E.D.N.A.
/// client instance, see [WebsocketServer.onActionRequest].
typedef ActionRequest = Future<void> Function(GameAction action);

/// Does what a connected client asked for, see
/// [WebsocketServer.onAuthRequest].
typedef AuthRequestHandler = Future<void> Function(AuthRequest request);

/// Handles the redirect the Frontier Auth service sent to this instance and
/// returns what the player should read in their browser, see
/// [WebsocketServer.onAuthCallback].
typedef AuthCallback = Future<String> Function(Map<String, String> query);

/// A server in pairing mode: for a short time a client which knows [code] can
/// get paired, see [WebsocketServer.startPairing].
class PairingSession {
  PairingSession(this.code, this.expiresAt);

  /// The six digits displayed to the player.
  final String code;
  final DateTime expiresAt;

  /// How many wrong proofs were sent, see [maxPairingAttempts].
  int failures = 0;
}

/// Tells E.D.N.A. client instances the complete state of the game.
///
/// The state is what [SessionStorage] and [PlayerJournal] hold here, which
/// this instance folds from the player journal. It is sent to every client on
/// connecting and whenever it changes, see [GameStateMessage]; the journal
/// events themselves never leave this instance.
///
/// Clients can send actions back, which this instance triggers in Elite
/// Dangerous - see [onActionRequest] and `Protocol`. This is done here and not
/// on the clients because this instance runs on the machine which runs the
/// game, and therefore has the key bindings of the player and can press keys.
///
/// The same holds for the login at Frontier: this instance is the one players
/// log in at - see [onAuthRequest], [onAuthCallback] and [broadcastAuth] - and
/// clients only see and ask about the result.
class WebsocketServer {
  static final WebsocketServer _instance = WebsocketServer._internal();

  factory WebsocketServer() => _instance;

  HttpServer? _server;
  final Set<WebSocket> _clients = {};

  /// The fingerprint of the certificate every connected client presented, so
  /// that clients which got unpaired can be disconnected.
  final Map<WebSocket, String> _clientFingerprints = {};

  /// The pairing mode of this server, `null` while no client can be paired.
  final ValueNotifier<PairingSession?> pairing = ValueNotifier<PairingSession?>(
    null,
  );
  Timer? _pairingTimer;

  /// What the TLS handshake of this server checks the certificates of clients
  /// against: the certificates of the paired clients, which are self-signed.
  /// Who actually gets in is decided by [_pairedClientOf] on top of that.
  SecurityContext? _tlsContext;

  /// Re-checks the state periodically, because a status file which stops being
  /// current does not change any file the state is watched by, see
  /// [_broadcastGameState].
  Timer? _gameStateTimer;

  /// The last game state sent to the clients, encoded, so that unchanged states
  /// are not sent again.
  String? _lastGameState;

  /// The IPv4 addresses this instance advertised to the local network.
  List<String> _advertisedAddresses = const <String>[];

  /// The IPv6 addresses clients can reach this instance at.
  List<String> _ipv6Addresses = const <String>[];

  /// The login state connected clients were told about last, sent to each new
  /// client so that it does not start out assuming anything.
  AuthStateMessage? _lastAuthState;

  /// The name of this device last sent to the clients.
  String? _lastDeviceName;

  /// Called for actions requested by connected clients, `null` if this instance
  /// does not trigger actions.
  ActionRequest? onActionRequest;

  /// Called for login and logout requests of connected clients, `null` if this
  /// instance does not log anyone in.
  AuthRequestHandler? onAuthRequest;

  /// Called for the redirect of the Frontier Auth service, which arrives as a
  /// plain HTTP request at [Protocol.authCallbackPath], `null` while this
  /// instance does not log anyone in.
  AuthCallback? onAuthCallback;

  WebsocketServer._internal();

  bool get isRunning => _server != null;
  int? get port => _server?.port;

  /// The port that clients may use to reach this instance manually, i.e.
  /// without mDNS discovery. `null` while this server is not running.
  int? get reachablePort => _server?.port;

  /// Human readable hints on how to reach this instance.
  List<String> get reachableEndpoints => [
    for (final address in _advertisedAddresses) '$address:${_server?.port}',
  ];

  /// Starts telling clients about the state of the game - which [SessionStorage]
  /// and [PlayerJournal] of this instance hold - and triggers actions requested
  /// by clients through [onActionRequest] (which may also be assigned later).
  ///
  /// [onAuthRequest] and [onAuthCallback] make this instance the place where
  /// players log into Frontier, see [onAuthRequest] and [onAuthCallback].
  Future<void> start({
    final ActionRequest? onActionRequest,
    final AuthRequestHandler? onAuthRequest,
    final AuthCallback? onAuthCallback,
  }) async {
    this.onActionRequest = onActionRequest;
    this.onAuthRequest = onAuthRequest;
    this.onAuthCallback = onAuthCallback;

    // A server which is still shutting down must be gone before a new one
    // takes its port, and its shutdown must not undo this start.
    await _stopping;
    this.onActionRequest = onActionRequest;
    this.onAuthRequest = onAuthRequest;
    this.onAuthCallback = onAuthCallback;

    if (isRunning) {
      return;
    }

    // Prefer the well-known E.D.N.A. port so that clients can connect manually
    // in networks where mDNS is unavailable; fall back to any free port.
    // HTTPS only, with the certificate of this instance, see `EdnaIdentity`:
    // Frontier only sends players back to an `https` address, see
    // `FrontierAuth.redirectUri`. Clients are asked for their certificate, but
    // not forced to present one: the browser of the player, which comes back
    // from Frontier, has none, and pairing happens before a client is known.
    // What a request may do depends on who sent it, see below.
    HttpServer? server;
    Object? lastBindError;
    for (final candidatePort in <int>[ednaPreferredPort, 0]) {
      try {
        final context = EdnaTrust().identity.securityContext();
        for (final client in EdnaTrust().clients) {
          final pem = client.certificatePem;
          if (pem != null) {
            context.setTrustedCertificatesBytes(utf8.encode(pem));
          }
        }
        _tlsContext = context;
        // Dual-stack, so that IPv4 and IPv6 clients can both connect; hosts
        // without IPv6 only listen on IPv4.
        try {
          server = await HttpServer.bindSecure(
            InternetAddress.anyIPv6,
            candidatePort,
            context,
            requestClientCertificate: true,
            v6Only: false,
          );
          break;
        } on SocketException catch (e) {
          debugPrint('E.D.N.A. WS: no IPv6 on port $candidatePort ($e).');
        }
        server = await HttpServer.bindSecure(
          InternetAddress.anyIPv4,
          candidatePort,
          context,
          requestClientCertificate: true,
        );
        break;
      } catch (e) {
        lastBindError = e;
        debugPrint('E.D.N.A. WS: could not bind port $candidatePort: $e');
      }
    }

    if (server == null) {
      debugPrint('E.D.N.A. WS: unable to start server ($lastBindError).');
      return;
    }

    _server = server;
    _advertisedAddresses = await MdnsManager.localHostAddresses();
    _ipv6Addresses = await MdnsManager.localHostIpv6Addresses();
    debugPrint(
      'E.D.N.A. WS: listening on https://0.0.0.0:${server.port}; '
      'manual endpoints: '
      '${reachableEndpoints.isEmpty ? '<none detected>' : reachableEndpoints.join(', ')}',
    );

    // Advertise via mDNS without pinning a host name: Avahi's DBus
    // `AddService` expects an FQDN there and rejects IP literals with
    // InvalidHostNameError (bonsoir_linux passes the first address through
    // 1:1). Clients prefer routable IPv4 addresses anyway, see
    // `_bestHostOf` in mdns_manager.dart.
    await MdnsManager.instance.startAnnouncing(server.port);

    SessionStorage().addListener(_broadcastGameState);
    HudColors().addListener(_broadcastGameState);
    PlayerJournal().addListener(_broadcastGameState);
    _gameStateTimer = Timer.periodic(
      const Duration(seconds: 5),
      (final _) => _broadcastGameState(),
    );
    _broadcastGameState();

    EdnaTrust().addListener(_onTrustChanged);

    _server!.listen((final HttpRequest request) async {
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        final client = _pairedClientOf(request);
        if (client == null) {
          debugPrint(
            'E.D.N.A. WS: refused an unpaired client: '
            '${request.connectionInfo?.remoteAddress.address}',
          );
          request.response.statusCode = HttpStatus.forbidden;
          await request.response.close();
          return;
        }
        try {
          final socket = await WebSocketTransformer.upgrade(request);
          _clients.add(socket);
          _clientFingerprints[socket] = client.fingerprint;
          debugPrint(
            'E.D.N.A. WS: client connected: ${request.connectionInfo?.remoteAddress.address}',
          );

          // A client has to know the state of the game and the login of the
          // player from the start on, and not only from the next change of it.
          _lastDeviceName = EdnaTrust().deviceName;
          _sendTo(socket, DeviceNameMessage(_lastDeviceName!).encode());
          _sendTo(socket, _currentGameState().encode());
          final authState = _lastAuthState;
          if (authState != null) {
            _sendTo(socket, authState.encode());
          }

          socket.listen(
            (final message) =>
                _handleClientMessage(message, client.fingerprint),
            onDone: () {
              _clients.remove(socket);
              _clientFingerprints.remove(socket);
              debugPrint(
                'E.D.N.A. WS: client disconnected: '
                '${request.connectionInfo?.remoteAddress.address}',
              );
            },
            onError: (final error) {
              _clients.remove(socket);
              _clientFingerprints.remove(socket);
              debugPrint('E.D.N.A. WS: client error: $error');
            },
          );
        } catch (e) {
          debugPrint('E.D.N.A. WS: WebSocket upgrade failed: $e');
        }
      } else if (request.method == 'GET' &&
          request.uri.path == Protocol.authCallbackPath) {
        await _handleAuthCallback(request);
      } else if (request.method == 'POST' && request.uri.path == pairingPath) {
        await _handlePairing(request);
      } else {
        // Plain HTTP requests are used as a cheap reachability probe by the
        // "Connect manually…" dialog.
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'app': 'edna',
              'service': ednaServiceType,
              'port': _server?.port,
              'version': ednaVersion,
              'id': EdnaTrust().identity.id,
              'name': EdnaTrust().deviceName,
            }),
          );
        await request.response.close();
      }
    });
  }

  /// The paired client which sent [request], `null` if the request did not
  /// come with the certificate of a client this server was paired with.
  PairedPeer? _pairedClientOf(final HttpRequest request) {
    final certificate = request.certificate;
    if (certificate == null) {
      return null;
    }
    return EdnaTrust().clientByFingerprint(fingerprintOfDer(certificate.der));
  }

  /// Puts this server into pairing mode for [pairingDuration] and returns the
  /// session, whose [PairingSession.code] has to be shown to the player; see
  /// [pairingUrl] for the QR code.
  PairingSession startPairing() {
    _pairingTimer?.cancel();
    final session = PairingSession(
      generatePairingCode(),
      DateTime.now().add(pairingDuration),
    );
    pairing.value = session;
    _pairingTimer = Timer(pairingDuration, stopPairing);
    return session;
  }

  void stopPairing() {
    _pairingTimer?.cancel();
    _pairingTimer = null;
    pairing.value = null;
  }

  /// What the QR code of the pairing mode says, `null` outside of it or while
  /// this server does not run.
  PairingUrl? get pairingUrl {
    final session = pairing.value;
    final port = _server?.port;
    if (session == null || port == null) {
      return null;
    }
    final identity = EdnaTrust().identity;
    return PairingUrl(
      hosts: [..._advertisedAddresses, ..._ipv6Addresses],
      port: port,
      code: session.code,
      serverId: identity.id,
      serverFingerprint: identity.fingerprint,
      serverName: EdnaTrust().deviceName,
    );
  }

  /// Pairs a client which proves to know the code of the pairing mode.
  ///
  /// The client sends `{id, name, certificate, proof}`; the proof is bound to
  /// both certificates, see
  /// [pairingProof]. The pairing mode ends with the first success, and after
  /// [maxPairingAttempts] failures.
  Future<void> _handlePairing(final HttpRequest request) async {
    final session = pairing.value;
    var status = HttpStatus.forbidden;
    Object? answer = const {'error': 'not accepted'};
    try {
      if (session != null && DateTime.now().isBefore(session.expiresAt)) {
        final body = jsonDecode(await utf8.decodeStream(request));
        final id = body is Map ? body['id'] : null;
        final name = body is Map ? body['name'] : null;
        final proof = body is Map ? body['proof'] : null;
        final certificatePem = body is Map ? body['certificate'] : null;
        if (id is String &&
            name is String &&
            proof is String &&
            certificatePem is String) {
          final identity = EdnaTrust().identity;
          final clientFingerprint = fingerprintOfPem(certificatePem);
          final expected = pairingProof(
            code: session.code,
            role: 'client',
            clientFingerprint: clientFingerprint,
            serverFingerprint: identity.fingerprint,
          );
          if (constantTimeEquals(proof, expected)) {
            await EdnaTrust().rememberClient(
              PairedPeer(
                id: id,
                name: name,
                fingerprint: clientFingerprint,
                certificatePem: certificatePem,
              ),
            );
            _tlsContext?.setTrustedCertificatesBytes(
              utf8.encode(certificatePem),
            );
            stopPairing();
            debugPrint('E.D.N.A. WS: paired with client "$name" ($id)');
            status = HttpStatus.ok;
            answer = {
              'id': identity.id,
              'name': EdnaTrust().deviceName,
              'proof': pairingProof(
                code: session.code,
                role: 'server',
                clientFingerprint: clientFingerprint,
                serverFingerprint: identity.fingerprint,
              ),
            };
          } else if (++session.failures >= maxPairingAttempts) {
            debugPrint('E.D.N.A. WS: too many wrong pairing codes, stopping.');
            stopPairing();
          }
        }
      }
    } on Object catch (error) {
      debugPrint('E.D.N.A. WS: pairing request failed: $error');
      status = HttpStatus.badRequest;
    }
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer));
    await request.response.close();
  }

  /// Reacts to changes of who is paired and of the name of this device.
  void _onTrustChanged() {
    _dropUnpairedClients();
    final name = EdnaTrust().deviceName;
    if (name != _lastDeviceName) {
      _lastDeviceName = name;
      final message = DeviceNameMessage(name).encode();
      for (final client in _clients.toList()) {
        _sendTo(client, message);
      }
    }
  }

  /// Disconnects clients which are not paired any more.
  void _dropUnpairedClients() {
    for (final entry in _clientFingerprints.entries.toList()) {
      if (EdnaTrust().clientByFingerprint(entry.value) == null) {
        _clientFingerprints.remove(entry.key);
        _clients.remove(entry.key);
        unawaited(entry.key.close(WebSocketStatus.policyViolation));
      }
    }
  }

  /// Handles a message received from a client, which is either a request to
  /// trigger an action, a request about the Frontier login, or - for messages
  /// of other versions of E.D.N.A. - ignored.
  void _handleClientMessage(final Object? message, final String fingerprint) {
    if (message is! String) {
      return;
    }
    final deviceName = DeviceNameMessage.tryDecode(message);
    if (deviceName != null) {
      // The client was renamed, or tells its name for the first time.
      unawaited(
        EdnaTrust().updatePeerName(
          fingerprint: fingerprint,
          name: deviceName.name,
          isClient: true,
        ),
      );
      return;
    }
    final keyPress = KeyPressMessage.tryDecode(message);
    if (keyPress != null) {
      _handleActionRequest(keyPress);
      return;
    }
    final authRequest = AuthRequestMessage.tryDecode(message);
    if (authRequest == null) {
      return;
    }
    final handler = onAuthRequest;
    if (handler == null) {
      debugPrint(
        'E.D.N.A. WS: client asked for a ${authRequest.request} '
        'login, but this server does not log anyone in.',
      );
      return;
    }
    unawaited(
      handler(authRequest.request).catchError(
        (final Object error) => debugPrint(
          'E.D.N.A. WS: could not '
          '${authRequest.request.name} a client out of Frontier: $error',
        ),
      ),
    );
  }

  void _handleActionRequest(final KeyPressMessage request) {
    final actionRequest = onActionRequest;
    if (actionRequest == null) {
      debugPrint(
        'E.D.N.A. WS: client asked for '
        '${request.action.bindingName}, but this server does not trigger '
        'actions.',
      );
      return;
    }
    unawaited(
      actionRequest(request.action).catchError(
        (final Object error) => debugPrint(
          'E.D.N.A. WS: could not trigger ${request.action.bindingName} for '
          'a client: $error',
        ),
      ),
    );
  }

  /// The complete state of the game as this instance knows it right now.
  GameStateMessage _currentGameState() {
    final session = SessionStorage();
    final status = PlayerJournal().status;
    // The state of the game is over once its status file goes stale, the same
    // judgement this instance's own user interface makes.
    final running =
        session.isGameRunning &&
        (!PlayerJournal().hasLocalStatus || status.online);
    return GameStateMessage(
      loading: session.isLoading,
      running: running,
      status: status,
      system: session.systemMap?.toJson(),
      galaxy: session.galaxyMap?.toJson(),
      wing: session.wing?.toJson(),
      hud: HudColors().matrix.isStandard ? null : HudColors().matrix.toJson(),
      journal: {
        for (final record in session.stateRecords) record.event: record.rawJson,
      },
    );
  }

  /// Sends the current game state to every client, unless it is what they
  /// already have.
  void _broadcastGameState() {
    if (!isRunning) {
      return;
    }
    final message = _currentGameState().encode();
    if (message == _lastGameState) {
      return;
    }
    _lastGameState = message;
    for (final client in _clients.toList()) {
      _sendTo(client, message);
    }
  }

  /// Tells every connected client how far the login of the player has come, so
  /// that all E.D.N.A. instances show the same state the server is in.
  void broadcastAuth(final AuthStateMessage state) {
    _lastAuthState = state;
    final message = state.encode();
    for (final client in _clients.toList()) {
      _sendTo(client, message);
    }
  }

  void _sendTo(final WebSocket client, final String message) {
    try {
      client.add(message);
    } catch (e) {
      debugPrint('E.D.N.A. WS: error sending to client: $e');
      _clients.remove(client);
    }
  }

  /// Answers the redirect of the Frontier Auth service, which lands here as a
  /// plain HTTP request of the browser of the player, see [onAuthCallback].
  Future<void> _handleAuthCallback(final HttpRequest request) async {
    final handler = onAuthCallback;
    String message;
    if (handler == null) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      message = 'This E.D.N.A. instance does not log into Frontier.';
    } else {
      try {
        message = await handler(request.uri.queryParameters);
      } on Object catch (error) {
        request.response.statusCode = HttpStatus.badRequest;
        message = 'The login did not work: $error';
      }
    }
    debugPrint(
      'E.D.N.A. WS: Frontier login from '
      '${request.connectionInfo?.remoteAddress.address}: $message',
    );
    request.response.headers.contentType = ContentType.html;
    request.response.write(
      '<!doctype html><meta charset="utf-8">'
      '<meta name="viewport" content="width=device-width, '
      'initial-scale=1"><title>E.D.N.A.</title>'
      '<p>$message</p>',
    );
    await request.response.close();
  }

  /// The shutdown in progress, which a [start] right after it waits for: modes
  /// are switched back and forth without waiting for anything.
  Future<void>? _stopping;

  Future<void> stop() => _stopping ??= _stop().whenComplete(() {
    _stopping = null;
  });

  Future<void> _stop() async {
    EdnaTrust().removeListener(_onTrustChanged);
    stopPairing();
    _clientFingerprints.clear();
    _tlsContext = null;
    SessionStorage().removeListener(_broadcastGameState);
    HudColors().removeListener(_broadcastGameState);
    PlayerJournal().removeListener(_broadcastGameState);
    _gameStateTimer?.cancel();
    _gameStateTimer = null;
    _lastGameState = null;
    onActionRequest = null;
    onAuthRequest = null;
    onAuthCallback = null;
    _lastAuthState = null;

    // Tell the clients this server goes away, instead of just dropping them;
    // a client which does not answer the close handshake does not hold this up.
    final clients = _clients.toList();
    _clients.clear();
    await Future.wait([
      for (final client in clients)
        client
            .close(WebSocketStatus.goingAway, 'E.D.N.A. server stopped')
            .timeout(const Duration(seconds: 2), onTimeout: () {}),
    ]);

    // Only withdraw *this* instance's announcement; discovering remote
    // servers must keep working.
    await MdnsManager.instance.stopAnnouncing();

    final server = _server;
    _server = null;
    await server?.close(force: true);
    _advertisedAddresses = const <String>[];
    _ipv6Addresses = const <String>[];

    debugPrint('E.D.N.A. WS: server stopped');
  }
}
