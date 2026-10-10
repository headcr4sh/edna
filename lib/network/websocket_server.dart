import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/network/mdns_manager.dart';

/// Broadcasts local player journal events to E.D.N.A. client instances.
class WebsocketServer {
  static final WebsocketServer _instance = WebsocketServer._internal();

  factory WebsocketServer() => _instance;

  HttpServer? _server;
  final Set<WebSocket> _clients = {};
  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  PlayerJournalEventRecordSource? _source;

  /// The addresses this instance advertised to the local network.
  List<String> _advertisedAddresses = const <String>[];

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

  Future<void> start(final PlayerJournalEventRecordSource source) async {
    if (isRunning) {
      return;
    }

    _source = source;

    // Prefer the well-known E.D.N.A. port so that clients can connect manually
    // in networks where mDNS is unavailable; fall back to any free port.
    HttpServer? server;
    Object? lastBindError;
    for (final candidatePort in <int>[ednaPreferredPort, 0]) {
      try {
        server = await HttpServer.bind(InternetAddress.anyIPv4, candidatePort);
        break;
      } catch (e) {
        lastBindError = e;
        debugPrint(
            'E.D.N.A. WS: could not bind port $candidatePort: $e');
      }
    }

    if (server == null) {
      debugPrint('E.D.N.A. WS: unable to start server ($lastBindError).');
      return;
    }

    _server = server;
    _advertisedAddresses = await MdnsManager.localHostAddresses();
    debugPrint('E.D.N.A. WS: listening on 0.0.0.0:${server.port}; '
        'manual endpoints: '
        '${reachableEndpoints.isEmpty ? '<none detected>' : reachableEndpoints.join(', ')}');

    // Advertise via mDNS. The addresses of this host are passed along so that
    // clients are pointed at an IPv4 address this server can actually serve,
    // instead of whichever address (often a temporary IPv6 one) the mDNS
    // responder happens to report first.
    await MdnsManager.instance
        .startAnnouncing(server.port, hostAddresses: _advertisedAddresses);

    _subscription = _source!.stream().listen((final event) {
      final jsonValue = jsonEncode(event.rawJson);
      for (final client in _clients.toList()) {
        try {
          client.add(jsonValue);
        } catch (e) {
          debugPrint('E.D.N.A. WS: error sending to client: $e');
          _clients.remove(client);
        }
      }
    });

    _server!.listen((final HttpRequest request) async {
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        try {
          final socket = await WebSocketTransformer.upgrade(request);
          _clients.add(socket);
          debugPrint(
              'E.D.N.A. WS: client connected: ${request.connectionInfo?.remoteAddress.address}');

          socket.listen((final message) {
            // Messages from clients are ignored: the server only broadcasts.
          }, onDone: () {
            _clients.remove(socket);
            debugPrint('E.D.N.A. WS: client disconnected: '
                '${request.connectionInfo?.remoteAddress.address}');
          }, onError: (final error) {
            _clients.remove(socket);
            debugPrint('E.D.N.A. WS: client error: $error');
          });
        } catch (e) {
          debugPrint('E.D.N.A. WS: WebSocket upgrade failed: $e');
        }
      } else {
        // Plain HTTP requests are used as a cheap reachability probe by the
        // "Connect manually…" dialog.
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'app': 'edna',
            'service': ednaServiceType,
            'port': _server?.port,
          }));
        await request.response.close();
      }
    });
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;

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
