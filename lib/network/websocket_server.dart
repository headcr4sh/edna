import 'package:edna/network/service_health.dart' show ServiceHealth;
import 'package:edna/network/game_state_sync.dart';
import 'package:edna/network/remote_image_server.dart';
import 'package:edna/network/device_os.dart'
    show ednaOperatingSystem, normalizeOperatingSystem;
import 'package:edna/l10n/tr.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/network/identity.dart'
    show fingerprintOfDer, fingerprintOfPem;
import 'package:edna/network/device_name.dart' show normalizeDeviceName;
import 'package:edna/network/pairing.dart';
import 'package:edna/network/trust.dart';
import 'package:edna/network/web_client.dart';
import 'package:uuid/uuid.dart' show Uuid;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/version.dart' show ednaVersion;
import 'package:edna/ed_server_status/ed_server_status.dart' show ServerStatus;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/state_sections.dart' show StateSections;
import 'package:edna/debug/log_store.dart' show LogStore;
import 'package:edna/network/protocol.dart'
    show
        HostileRequestMessage,
        AuthRequest,
        AuthRequestMessage,
        AuthStateMessage,
        DataKind,
        DataRequestMessage,
        DataResultMessage,
        DeviceNameMessage,
        GameStateMessage,
        GalaxyCellsMessage,
        BookmarkRequestMessage,
        ColonisationRequestMessage,
        KeyPressMessage,
        PlannerRequestMessage,
        Protocol,
        WebAuthMessage;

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
/// this instance folds from the player journal. Every client gets it on
/// connecting and what changes from then on, see [GameStateSync]; the journal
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

  /// Notifies when a client connected or went away, see [isClientConnected].
  final ValueNotifier<int> connectionChanges = ValueNotifier<int>(0);

  /// Whether the client with the certificate - or, for browsers, the token -
  /// [fingerprint] is connected right now.
  bool isClientConnected(final String fingerprint) =>
      _clientFingerprints.containsValue(fingerprint);

  /// How many browsers are connected but have not said who they are yet.
  int get browsersConnecting => _unauthenticatedBrowsers;

  /// The clients which want deltas of the game state, see [GameStateSync], and
  /// whether they were sent the state these start from.
  final Map<WebSocket, bool> _deltaClients = {};

  void _track(
    final WebSocket socket,
    final String fingerprint, {
    required final bool deltas,
  }) {
    _clients.add(socket);
    if (deltas) _deltaClients[socket] = false;
    _gameStateTimer ??= Timer.periodic(
      const Duration(seconds: 5),
      (final _) => _broadcastGameState(),
    );
    // Let catalogue imports skip collecting cell IDs when no local map
    // or remote client is listening.
    _galaxyCellSubscription ??= GalaxyCellChanges.local.stream.listen(
      (cells) => _broadcastGalaxyUpdate(GalaxyCellsMessage(cells)),
    );
    _clientFingerprints[socket] = fingerprint;
    connectionChanges.value++;
  }

  void _untrack(final WebSocket socket) {
    final known = _clients.remove(socket);
    _deltaClients.remove(socket);
    if (_clients.isEmpty) {
      _gameStateTimer?.cancel();
      _gameStateTimer = null;
      _pendingGameState?.cancel();
      _pendingGameState = null;
      _gameState.clear();
      unawaited(_galaxyCellSubscription?.cancel());
      _galaxyCellSubscription = null;
    }
    final named = _clientFingerprints.remove(socket) != null;
    if (known || named) connectionChanges.value++;
  }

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
  StreamSubscription<Set<int>>? _galaxyCellSubscription;
  StreamSubscription<void>? _galaxyVisitSubscription;
  StreamSubscription<Set<int>>? _galaxyScanSubscription;
  StreamSubscription<String>? _edsmSubscription;

  /// The last game state sent to the clients, so that only what changed is
  /// sent again.
  final GameStateSender _gameState = GameStateSender();

  /// Waits for further changes before the game state is sent, see
  /// [_broadcastGameState].
  Timer? _pendingGameState;
  static const Duration _gameStateDelay = Duration(milliseconds: 100);

  /// The IPv4 addresses this instance advertised to the local network.
  List<String> _advertisedAddresses = const <String>[];

  /// The IPv6 addresses clients can reach this instance at.
  List<String> _ipv6Addresses = const <String>[];

  /// The login state connected clients were told about last, sent to each new
  /// client so that it does not start out assuming anything.
  AuthStateMessage? _lastAuthState;

  /// Asks Frontier for the status of the game servers now and then, which
  /// clients are told about.
  Timer? _statusTimer;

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

  /// Asks the journal host to refresh its active commander's Carrier.

  /// The web client delivered to browsers, `null` if this installation has
  /// none, see [WebClientAssets.locate].
  WebClientAssets? webClient;

  /// How many WebSocket connections of browsers wait for their [WebAuthMessage]
  /// and for how long, see [_acceptBrowser].
  int _unauthenticatedBrowsers = 0;
  static const int maxUnauthenticatedBrowsers = 8;
  static const Duration webAuthTimeout = Duration(seconds: 5);

  WebsocketServer._internal();

  /// The first port this server tries: [ednaPreferredPort], then the ones
  /// up to [ednaLastPort], see [start]. Tests, which run side by side, set
  /// another one and take that alone (0: any free one).
  @visibleForTesting
  static int listenPort = ednaPreferredPort;

  /// The ports [start] tries, in order.
  static List<int> get _ports => listenPort == ednaPreferredPort
      ? [for (var p = ednaPreferredPort; p <= ednaLastPort; p++) p]
      : [listenPort];

  /// The address listened at; `null` for all interfaces, IPv4 and IPv6. The
  /// tests listen at the loop-back interface alone.
  static InternetAddress? bindAddress;

  bool get isRunning => _server != null;

  /// Why the server does not run although it was started, in words for the
  /// player; `null` while it runs or was not started. Changes are told by
  /// [connectionChanges].
  String? get startFailure => _startFailure;
  String? _startFailure;
  int? get port => _server?.port;

  /// The port that clients may use to reach this instance manually, i.e.
  /// without mDNS discovery. `null` while this server is not running.
  int? get reachablePort => _server?.port;

  /// Human readable hints on how to reach this instance.
  List<String> get reachableEndpoints => [
    for (final address in _advertisedAddresses) '$address:${_server?.port}',
  ];

  /// The addresses a browser opens this server's web app at, best first;
  /// empty while the server is not running.
  List<String> get webAddresses {
    final port = _server?.port;
    if (port == null) {
      return const [];
    }
    return [
      for (final host in _advertisedAddresses) 'https://$host:$port/',
      for (final host in _ipv6Addresses) 'https://[$host]:$port/',
    ];
  }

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

    // The well-known E.D.N.A. port if it is free: clients connect to it
    // manually in networks where mDNS is unavailable. Taken (by another
    // E.D.N.A., most likely), the next one up to [ednaLastPort]: the redirect
    // address of the Frontier login is registered for each of them, see
    // `FrontierAuth.redirectUri` - any other port would break that login.
    // HTTPS only, with the certificate of this instance, see `EdnaIdentity`:
    // Frontier only sends players back to an `https` address. Clients are
    // asked for their certificate, but not forced to present one: the browser
    // of the player, which comes back from Frontier, has none, and pairing
    // happens before a client is known.
    // What a request may do depends on who sent it, see below.
    HttpServer? server;
    try {
      final context = EdnaTrust().identity.securityContext();
      for (final client in EdnaTrust().clients) {
        final pem = client.certificatePem;
        if (pem != null) {
          context.setTrustedCertificatesBytes(utf8.encode(pem));
        }
      }
      _tlsContext = context;
      server = await _bindFirstFree(context);
    } catch (e) {
      // The player reads about it at the Frontier login, which needs this
      // port, see `FrontierAuth._redirectUri`, and where devices are paired.
      final ports = '${_ports.first}-${_ports.last}';
      _startFailure = e is SocketException && _isAddressInUse(e)
          ? tr(
              'Ports {ports} are used by other programs, most likely other '
              'E.D.N.A.s that are still running. Quit one and start E.D.N.A. '
              'again.',
              {'ports': ports},
            )
          : tr('The server cannot listen at port {port}: {error}', {
              'port': ports,
              'error': e,
            });
      connectionChanges.value++;
      app.log(
        'The E.D.N.A. server cannot listen at ports $ports - '
        'most likely another program uses it - and does not run: $e',
        name: 'WebsocketServer',
        level: 1000,
      );
      return;
    }

    _server = server;
    _startFailure = null;
    connectionChanges.value++;
    webClient = WebClientAssets.locate();
    debugPrint(
      'E.D.N.A. WS: web client: '
      '${webClient?.root.path ?? '<not installed, see EDNA_WEB_DIR>'}',
    );
    _advertisedAddresses = await MdnsManager.localHostAddresses();
    _ipv6Addresses = await MdnsManager.localHostIpv6Addresses();
    debugPrint(
      'E.D.N.A. WS: listening on https://${server.address.address}:'
      '${server.port}; '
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
    _edsmSubscription = GalaxyCellChanges.local.edsmChanges.listen(
      (system) => _broadcastGalaxyUpdate(
        GalaxyCellsMessage(const {}, edsmSystem: system),
      ),
    );
    _galaxyScanSubscription = GalaxyCellChanges.local.scans.listen(
      (addresses) => _broadcastGalaxyUpdate(
        GalaxyCellsMessage(const {}, scans: addresses),
      ),
    );
    _galaxyVisitSubscription = GalaxyCellChanges.local.visits.listen(
      (_) => _broadcastGalaxyUpdate(
        const GalaxyCellsMessage({}, visitsChanged: true),
      ),
    );
    HudColors().addListener(_broadcastGameState);
    ServerStatus.instance.addListener(_broadcastGameState);
    ServiceHealth.instance.addListener(_broadcastGameState);
    _statusTimer = Timer.periodic(
      const Duration(minutes: 5),
      (final _) => ServerStatus.instance.refresh(),
    );
    ServerStatus.instance.refresh();
    PlayerJournal().addListener(_broadcastGameState);

    EdnaTrust().addListener(_onTrustChanged);

    _server!.listen((final HttpRequest request) async {
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        final client = _pairedClientOf(request);
        if (client == null) {
          // No certificate: apps present one, browsers cannot. A page of this
          // server's own web client may still identify itself by its token.
          if (isSameOrigin(request)) {
            await _acceptBrowser(request);
            return;
          }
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
          _track(
            socket,
            client.fingerprint,
            deltas: GameStateSync.isRequestedBy(request.uri),
          );
          debugPrint(
            'E.D.N.A. WS: client connected: ${request.connectionInfo?.remoteAddress.address}',
          );

          _greet(socket);

          socket.listen(
            (final message) =>
                _handleClientMessage(message, client.fingerprint, socket),
            onDone: () {
              _untrack(socket);
              debugPrint(
                'E.D.N.A. WS: client disconnected: '
                '${request.connectionInfo?.remoteAddress.address}',
              );
            },
            onError: (final error) {
              _untrack(socket);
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
      } else if (request.method == 'POST' &&
          request.uri.path == Protocol.webPairPath) {
        await _handleWebPairing(request);
      } else if ((request.method == 'GET' || request.method == 'HEAD') &&
          await serveRemoteImage(request, paired: () => _isPaired(request))) {
        return;
      } else if ((request.method == 'GET' || request.method == 'HEAD') &&
          await _serveWebClient(request)) {
        return;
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
              'os': ednaOperatingSystem(),
            }),
          );
        await request.response.close();
      }
    });
  }

  /// Whether [e] says that another program listens at the port already:
  /// `EADDRINUSE` on Linux (98), macOS (48) and Windows (10048).
  /// Listens at the first of [_ports] which no other program uses.
  static Future<HttpServer> _bindFirstFree(
    final SecurityContext context,
  ) async {
    final ports = _ports;
    for (final port in ports.take(ports.length - 1)) {
      try {
        return await _bind(port, context);
      } on SocketException catch (e) {
        if (!_isAddressInUse(e)) rethrow;
        debugPrint('E.D.N.A. WS: port $port is taken, trying the next.');
      }
    }
    return _bind(ports.last, context);
  }

  /// Listens at [port]: dual-stack, so that IPv4 and IPv6 clients can both
  /// connect; hosts without IPv6 only listen on IPv4.
  static Future<HttpServer> _bind(
    final int port,
    final SecurityContext context,
  ) async {
    final only = bindAddress;
    if (only != null) {
      return HttpServer.bindSecure(
        only,
        port,
        context,
        requestClientCertificate: true,
      );
    }
    try {
      return await HttpServer.bindSecure(
        InternetAddress.anyIPv6,
        port,
        context,
        requestClientCertificate: true,
        v6Only: false,
      );
    } on SocketException catch (e) {
      if (_isAddressInUse(e)) rethrow;
      debugPrint('E.D.N.A. WS: no IPv6 on port $port ($e).');
      return HttpServer.bindSecure(
        InternetAddress.anyIPv4,
        port,
        context,
        requestClientCertificate: true,
      );
    }
  }

  static bool _isAddressInUse(final SocketException e) =>
      const {98, 48, 10048}.contains(e.osError?.errorCode);

  /// A client has to know the state of the game and the login of the player
  /// from the start on, and not only from the next change of it.
  void _greet(final WebSocket socket) {
    _lastDeviceName = EdnaTrust().deviceName;
    _sendTo(
      socket,
      DeviceNameMessage(_lastDeviceName!, os: ednaOperatingSystem()).encode(),
    );
    // A client which wants deltas asks for the state, see [_syncGameState].
    if (!_deltaClients.containsKey(socket)) {
      final state = currentGameState();
      _publishGameState(state, except: socket);
      _sendTo(socket, state.encode());
    }
    final authState = _lastAuthState;
    if (authState != null) {
      _sendTo(socket, authState.encode());
    }
  }

  /// Delivers the web client to a browser: `/` (for requests which want a
  /// page - apps probing the server get the JSON below) and the files the page
  /// loads. Returns whether [request] was answered.
  Future<bool> _serveWebClient(final HttpRequest request) async {
    final path = request.uri.path;
    final wantsPage =
        request.headers.value('accept')?.contains('text/html') ?? false;
    if (path == '/' || path == '/index.html') {
      if (!wantsPage && path == '/') {
        return false;
      }
      final assets = webClient;
      final index = assets?.resolve('/');
      if (assets == null || index == null) {
        applyWebSecurityHeaders(request.response);
        request.response
          ..statusCode = HttpStatus.serviceUnavailable
          ..headers.contentType = ContentType.html
          ..write(webClientMissingPage);
        await request.response.close();
        return true;
      }
      await assets.serve(request, index);
      return true;
    }
    final assets = webClient;
    final file = assets?.resolve(path);
    if (assets == null || file == null) {
      return false;
    }
    await assets.serve(request, file);
    return true;
  }

  /// Reads the body of [request], at most [limit] bytes.
  Future<String> _readBody(
    final HttpRequest request, {
    final int limit = 4096,
  }) async {
    final bytes = <int>[];
    await for (final chunk in request) {
      bytes.addAll(chunk);
      if (bytes.length > limit) {
        throw const FormatException('request too large');
      }
    }
    return utf8.decode(bytes);
  }

  /// Pairs a browser: it sends `{code, name}` from a page of this server and
  /// gets a token which it has to present from then on, see [WebAuthMessage].
  ///
  /// Browsers cannot present a certificate, which is what proves apps, so the
  /// code is the only proof; it is not bound to anything the browser could
  /// check about this server. The page therefore only ever sends it to the
  /// address it was loaded from. The attempts count against the same limit as
  /// those of apps, and the pairing mode ends with the first success.
  Future<void> _handleWebPairing(final HttpRequest request) async {
    var status = HttpStatus.forbidden;
    Object answer = const {'error': 'forbidden'};
    try {
      if (!isSameOrigin(request)) {
        // Another site's page tries to pair the browser of the player.
      } else {
        final session = pairing.value;
        if (session == null || !DateTime.now().isBefore(session.expiresAt)) {
          status = HttpStatus.conflict;
          answer = const {'error': 'not_pairing'};
        } else {
          final body = jsonDecode(await _readBody(request));
          final code = body is Map ? body['code'] : null;
          final name = body is Map ? body['name'] : null;
          if (code is! String) {
            status = HttpStatus.badRequest;
            answer = const {'error': 'bad_request'};
          } else if (constantTimeEquals(code.trim(), session.code)) {
            final token = generateWebToken();
            final peerName =
                normalizeDeviceName(name is String ? name : null) ??
                'Web browser';
            await EdnaTrust().rememberClient(
              PairedPeer(
                id: const Uuid().v4(),
                name: peerName,
                fingerprint: webTokenFingerprint(token),
              ),
            );
            stopPairing();
            debugPrint('E.D.N.A. WS: paired with web browser "$peerName"');
            status = HttpStatus.ok;
            answer = {
              'token': token,
              'name': peerName,
              'serverName': EdnaTrust().deviceName,
              'serverId': EdnaTrust().identity.id,
            };
          } else {
            final left = maxPairingAttempts - ++session.failures;
            if (left <= 0) {
              debugPrint(
                'E.D.N.A. WS: too many wrong pairing codes, stopping.',
              );
              stopPairing();
            }
            answer = {
              'error': 'wrong_code',
              'attemptsLeft': left < 0 ? 0 : left,
            };
          }
        }
      }
    } on Object catch (error) {
      debugPrint('E.D.N.A. WS: web pairing request failed: $error');
      status = HttpStatus.badRequest;
      answer = const {'error': 'bad_request'};
    }
    applyWebSecurityHeaders(request.response);
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer));
    await request.response.close();
  }

  /// Takes the WebSocket connection of a browser: it is upgraded, but nothing
  /// is sent and nothing is believed until the browser proves in its first
  /// message that it was paired - and does so within [webAuthTimeout]. Only a
  /// few such connections are waited for at a time.
  Future<void> _acceptBrowser(final HttpRequest request) async {
    if (_unauthenticatedBrowsers >= maxUnauthenticatedBrowsers) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }
    final WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } catch (e) {
      debugPrint('E.D.N.A. WS: WebSocket upgrade failed: $e');
      return;
    }
    _unauthenticatedBrowsers++;
    String? fingerprint;
    var waiting = true;
    void stopWaiting() {
      if (waiting) {
        waiting = false;
        _unauthenticatedBrowsers--;
      }
    }

    final timer = Timer(webAuthTimeout, () {
      if (fingerprint == null) {
        unawaited(socket.close(Protocol.unpairedCloseCode, 'unauthenticated'));
      }
    });
    void forget() {
      timer.cancel();
      stopWaiting();
      _untrack(socket);
    }

    socket.listen(
      (final message) {
        if (message is! String) return;
        final known = fingerprint;
        if (known != null) {
          _handleClientMessage(message, known, socket);
          return;
        }
        final auth = WebAuthMessage.tryDecode(message);
        final candidate = auth == null ? null : webTokenFingerprint(auth.token);
        if (candidate == null ||
            EdnaTrust().clientByFingerprint(candidate) == null) {
          timer.cancel();
          unawaited(socket.close(Protocol.unpairedCloseCode, 'unpaired'));
          return;
        }
        fingerprint = candidate;
        timer.cancel();
        stopWaiting();
        _track(
          socket,
          candidate,
          deltas: GameStateSync.isRequestedBy(request.uri),
        );
        debugPrint('E.D.N.A. WS: web browser connected');
        _greet(socket);
      },
      onDone: forget,
      onError: (final Object error) {
        forget();
        debugPrint('E.D.N.A. WS: browser error: $error');
      },
    );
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

  /// Whether [request] came from a paired client: an app by its certificate,
  /// a browser by its token (`Authorization: Bearer <token>`), see
  /// [WebAuthMessage].
  bool _isPaired(final HttpRequest request) {
    if (_pairedClientOf(request) != null) return true;
    final auth = request.headers.value(HttpHeaders.authorizationHeader);
    if (auth == null || !auth.startsWith('Bearer ')) return false;
    final token = auth.substring('Bearer '.length).trim();
    return token.isNotEmpty &&
        EdnaTrust().clientByFingerprint(webTokenFingerprint(token)) != null;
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
                os: normalizeOperatingSystem(body is Map ? body['os'] : null),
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
              'os': ednaOperatingSystem(),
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
      final message = DeviceNameMessage(
        name,
        os: ednaOperatingSystem(),
      ).encode();
      for (final client in _clients.toList()) {
        _sendTo(client, message);
      }
    }
  }

  /// Disconnects clients which are not paired any more.
  void _dropUnpairedClients() {
    for (final entry in _clientFingerprints.entries.toList()) {
      if (EdnaTrust().clientByFingerprint(entry.value) == null) {
        _untrack(entry.key);
        unawaited(entry.key.close(WebSocketStatus.policyViolation));
      }
    }
  }

  /// Handles a message received from a client, which is either a request to
  /// trigger an action, a request about the Frontier login, or - for messages
  /// of other versions of E.D.N.A. - ignored.
  void _handleClientMessage(
    final Object? message,
    final String fingerprint,
    final WebSocket socket,
  ) {
    if (message is! String) {
      return;
    }
    if (GameStateSync.tryDecodeRequest(message) case final have?) {
      _syncGameState(socket, have);
      return;
    }
    final dataRequest = DataRequestMessage.tryDecode(message);
    if (dataRequest != null) {
      unawaited(_answerData(dataRequest, socket));
      return;
    }
    final deviceName = DeviceNameMessage.tryDecode(message);
    if (deviceName != null) {
      // The client was renamed, or tells its name for the first time.
      unawaited(
        EdnaTrust().updatePeerName(
          fingerprint: fingerprint,
          name: deviceName.name,
          os: deviceName.os,
          isClient: true,
        ),
      );
      return;
    }
    final planner = PlannerRequestMessage.tryDecode(message);
    if (planner != null) {
      unawaited(
        SessionStorage().plannerPart
            .handle(planner)
            .catchError(
              (final Object error) =>
                  debugPrint('E.D.N.A. WS: planner request failed: $error'),
            ),
      );
      return;
    }
    final bookmark = BookmarkRequestMessage.tryDecode(message);
    if (bookmark != null) {
      unawaited(
        SessionStorage().bookmarksPart
            .handle(bookmark)
            .catchError(
              (final Object error) =>
                  debugPrint('E.D.N.A. WS: bookmark request failed: $error'),
            ),
      );
      return;
    }
    final hostile = HostileRequestMessage.tryDecode(message);
    if (hostile != null) {
      SessionStorage().hostilePart.handle(hostile);
      return;
    }
    final colonisation = ColonisationRequestMessage.tryDecode(message);
    if (colonisation != null) {
      unawaited(
        SessionStorage().colonisationPart
            .handle(colonisation)
            .catchError(
              (final Object error) => debugPrint(
                'E.D.N.A. WS: colonisation request failed: $error',
              ),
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

  /// Fetches what a client asked for - the only way a client gets data of the
  /// internet - and sends it back to that client alone.
  Future<void> _answerData(
    final DataRequestMessage request,
    final WebSocket socket,
  ) async {
    DataResultMessage result;
    try {
      result = DataResultMessage(
        request.id,
        data: switch (request.kind) {
          DataKind.logs => await LogStore.instance.answer(request.params),
          DataKind.deleteScreenshot =>
            await SessionStorage().galleryPart.delete(request.params),
          DataKind.describeScreenshot =>
            await SessionStorage().galleryPart.describe(request.params),
          _ => await RemoteData.instance.get(request.kind, request.params),
        },
      );
    } on Object catch (error) {
      result = DataResultMessage(request.id, error: '$error');
    }
    _sendTo(socket, result.encode());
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

  /// Whether the game runs. It is over once its status file goes stale, the
  /// same judgement this instance's own user interface makes.
  static bool get gameRunning =>
      SessionStorage().isGameRunning &&
      (!PlayerJournal().hasLocalStatus || PlayerJournal().status.online);

  /// The complete state of the game as this instance knows it right now.
  GameStateMessage currentGameState() {
    final session = SessionStorage();
    final running = gameRunning;
    final status = running
        ? PlayerJournal().status
        : PlayerJournal().lastKnownStatus;
    return GameStateMessage(
      loading: session.isLoading,
      running: running,
      status: status,
      system: session.systemMap?.toJson(),
      galaxy: session.galaxyMap?.toJson(),
      cargo: session.cargo?.toJson(),
      cmdr: session.cmdr?.toJson(),
      sections: StateSections.instance.produceAll(),
      wing: session.wing?.toJson(),
      chat: [for (final m in session.chat) m.toJson()],
      edServer: ServerStatus.instance.toJson(),
      gameVersion: running ? session.gameVersion.value : null,
      hud: HudColors().toJson(),
      journal: {
        for (final record in session.stateRecords) record.event: record.rawJson,
      },
    );
  }

  /// Sends the clients what changed in the game state. One event of the game
  /// is often told several times, by the journal, the status file and the
  /// features following them: they are sent together.
  void _broadcastGameState() {
    // The full visit history alone can be several MB. Avoid building it
    // on every journal notification when nobody is listening.
    if (!isRunning || _clients.isEmpty) return;
    _pendingGameState ??= Timer(_gameStateDelay, () {
      _pendingGameState = null;
      if (isRunning && _clients.isNotEmpty) {
        _publishGameState(currentGameState());
      }
    });
  }

  /// Brings every client but [except] to [state], unless it is what they
  /// already have.
  void _publishGameState(
    final GameStateMessage state, {
    final WebSocket? except,
  }) {
    final delta = _gameState.update(state.toJson());
    if (delta == null) return;
    String? complete;
    for (final client in _clients.toList()) {
      if (client == except) continue;
      switch (_deltaClients[client]) {
        case true:
          _sendTo(client, delta);
        case null:
          _sendTo(client, complete ??= state.encode());
        case false:
        // Has not asked for the state yet.
      }
    }
  }

  /// Sends [socket] the blocks of the game state it does not [have], and from
  /// now on what changes.
  void _syncGameState(final WebSocket socket, final Map<String, String> have) {
    if (!_deltaClients.containsKey(socket)) return;
    _publishGameState(currentGameState(), except: socket);
    _deltaClients[socket] = true;
    _sendTo(socket, _gameState.answer(have));
  }

  void _broadcastGalaxyUpdate(final GalaxyCellsMessage update) {
    if (!isRunning || _clients.isEmpty) return;
    final message = update.encode();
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
      _untrack(client);
    }
  }

  /// Answers the redirect of the Frontier Auth service, which lands here as a
  /// plain HTTP request of the browser of the player, see [onAuthCallback].
  Future<void> _handleAuthCallback(final HttpRequest request) async {
    final handler = onAuthCallback;
    String message;
    if (handler == null) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      message = tr('This E.D.N.A. instance does not log into Frontier.');
    } else {
      try {
        message = await handler(request.uri.queryParameters);
      } on Object catch (error) {
        request.response.statusCode = HttpStatus.badRequest;
        message = tr('The login did not work: {error}', {'error': error});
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
      '<p>${const HtmlEscape().convert(message)}</p>',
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
    _startFailure = null;
    EdnaTrust().removeListener(_onTrustChanged);
    stopPairing();
    _clientFingerprints.clear();
    connectionChanges.value++;
    _tlsContext = null;
    SessionStorage().removeListener(_broadcastGameState);
    unawaited(_galaxyCellSubscription?.cancel());
    _galaxyCellSubscription = null;
    unawaited(_galaxyVisitSubscription?.cancel());
    _galaxyVisitSubscription = null;
    unawaited(_galaxyScanSubscription?.cancel());
    _galaxyScanSubscription = null;
    unawaited(_edsmSubscription?.cancel());
    _edsmSubscription = null;
    HudColors().removeListener(_broadcastGameState);
    ServerStatus.instance.removeListener(_broadcastGameState);
    ServiceHealth.instance.removeListener(_broadcastGameState);
    _statusTimer?.cancel();
    _statusTimer = null;
    PlayerJournal().removeListener(_broadcastGameState);
    _gameStateTimer?.cancel();
    _gameStateTimer = null;
    _pendingGameState?.cancel();
    _pendingGameState = null;
    _gameState.clear();
    _deltaClients.clear();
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
