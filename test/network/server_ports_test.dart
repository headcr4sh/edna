import 'dart:io' show InternetAddress, ServerSocket, SocketException;

import 'package:edna/network/mdns_manager.dart'
    show ednaLastPort, ednaPreferredPort;
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/network/websocket_server.dart' show WebsocketServer;
import 'package:flutter_test/flutter_test.dart';

/// Takes [ports] at the loop-back interface, as another program would; those
/// another program (an E.D.N.A. running here) holds already are taken anyway.
Future<List<ServerSocket>> _occupy(final Iterable<int> ports) async => [
  for (final port in ports) ?await _tryBind(port),
];

Future<ServerSocket?> _tryBind(final int port) async {
  try {
    // All interfaces, as another program would: the very address the server
    // binds would be refused by Dart within this process, not as "in use"
    // by the system.
    return await ServerSocket.bind(InternetAddress.anyIPv4, port);
  } on SocketException {
    return null;
  }
}

void main() {
  late List<ServerSocket> taken;

  setUp(() async {
    await EdnaTrust().initialize();
    WebsocketServer.listenPort = ednaPreferredPort;
    taken = [];
  });

  tearDown(() async {
    await WebsocketServer().stop();
    WebsocketServer.listenPort = 0;
    for (final socket in taken) {
      await socket.close();
    }
  });

  test('the server takes the next port when 7500 is taken', () async {
    taken = await _occupy([ednaPreferredPort]);

    await WebsocketServer().start();

    expect(
      WebsocketServer().isRunning,
      isTrue,
      reason: WebsocketServer().startFailure,
    );
    expect(
      WebsocketServer().port,
      inInclusiveRange(ednaPreferredPort + 1, ednaLastPort),
    );
  });

  test('with every port taken it says which ones', () async {
    taken = await _occupy([
      for (var p = ednaPreferredPort; p <= ednaLastPort; p++) p,
    ]);

    await WebsocketServer().start();

    expect(WebsocketServer().isRunning, isFalse);
    expect(WebsocketServer().startFailure, contains('7500-7510'));
  });
}
