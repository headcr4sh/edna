import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/network/self_signed_certificate.dart'
    show ednaServerSecurityContext;
import 'package:edna/network/protocol.dart'
    show
        AuthRequest,
        AuthRequestMessage,
        AuthStateMessage,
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

/// Broadcasts local player journal events to E.D.N.A. client instances.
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
  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  PlayerJournalEventRecordSource? _source;

  /// The addresses this instance advertised to the local network.
  List<String> _advertisedAddresses = const <String>[];

  /// The login state connected clients were told about last, sent to each new
  /// client so that it does not start out assuming anything.
  AuthStateMessage? _lastAuthState;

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

  /// Starts broadcasting events of [source] and triggers actions requested by
  /// clients through [onActionRequest] (which may also be assigned later).
  ///
  /// [onAuthRequest] and [onAuthCallback] make this instance the place where
  /// players log into Frontier, see [onAuthRequest] and [onAuthCallback].
  Future<void> start(
    final PlayerJournalEventRecordSource source, {
    final ActionRequest? onActionRequest,
    final AuthRequestHandler? onAuthRequest,
    final AuthCallback? onAuthCallback,
  }) async {
    this.onActionRequest = onActionRequest;
    this.onAuthRequest = onAuthRequest;
    this.onAuthCallback = onAuthCallback;

    if (isRunning) {
      return;
    }

    _source = source;

    // Prefer the well-known E.D.N.A. port so that clients can connect manually
    // in networks where mDNS is unavailable; fall back to any free port.
    // HTTPS with the certificate shipped with E.D.N.A.: Frontier only sends
    // players back to an `https` address, see `FrontierAuth.redirectUri`.
    HttpServer? server;
    Object? lastBindError;
    for (final candidatePort in <int>[ednaPreferredPort, 0]) {
      try {
        server = await HttpServer.bindSecure(
          InternetAddress.anyIPv4,
          candidatePort,
          ednaServerSecurityContext(),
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

    _subscription = _source!.stream().listen((final event) {
      final jsonValue = jsonEncode(event.rawJson);
      for (final client in _clients.toList()) {
        _sendTo(client, jsonValue);
      }
    });

    _server!.listen((final HttpRequest request) async {
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        try {
          final socket = await WebSocketTransformer.upgrade(request);
          _clients.add(socket);
          debugPrint(
            'E.D.N.A. WS: client connected: ${request.connectionInfo?.remoteAddress.address}',
          );

          // A client has to know how far the login of the player has come from
          // the start on, and not only from the next change of it.
          final authState = _lastAuthState;
          if (authState != null) {
            _sendTo(socket, authState.encode());
          }

          socket.listen(
            _handleClientMessage,
            onDone: () {
              _clients.remove(socket);
              debugPrint(
                'E.D.N.A. WS: client disconnected: '
                '${request.connectionInfo?.remoteAddress.address}',
              );
            },
            onError: (final error) {
              _clients.remove(socket);
              debugPrint('E.D.N.A. WS: client error: $error');
            },
          );
        } catch (e) {
          debugPrint('E.D.N.A. WS: WebSocket upgrade failed: $e');
        }
      } else if (request.method == 'GET' &&
          request.uri.path == Protocol.authCallbackPath) {
        await _handleAuthCallback(request);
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
            }),
          );
        await request.response.close();
      }
    });
  }

  /// Handles a message received from a client, which is either a request to
  /// trigger an action, a request about the Frontier login, or - for messages
  /// of other versions of E.D.N.A. - ignored.
  void _handleClientMessage(final Object? message) {
    if (message is! String) {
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

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    onActionRequest = null;
    onAuthRequest = null;
    onAuthCallback = null;
    _lastAuthState = null;

    for (final client in _clients.toList()) {
      await client.close();
    }
    _clients.clear();

    // Only withdraw *this* instance's announcement; discovering remote
    // servers must keep working.
    await MdnsManager.instance.stopAnnouncing();

    await _server?.close(force: true);
    _server = null;
    _advertisedAddresses = const <String>[];

    debugPrint('E.D.N.A. WS: server stopped');
  }
}
