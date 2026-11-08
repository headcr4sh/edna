import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:edna/network/self_signed_certificate.dart';

void main() {
  test('clients trust the certificate an E.D.N.A. server answers with', () async {
    // A server does not only load its certificate: the browser of the player is
    // redirected to plain HTTPS on this very port, so both have to work.
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      ednaServerSecurityContext(),
    );
    server.listen((final request) {
      WebSocketTransformer.upgrade(request).then((final socket) {
        socket.add('{"event":"Fileheader","name":"E.D.N.A."}');
        socket.close();
      });
    });

    // Reached by its address and not by the name the certificate was made for,
    // which is how clients find a server in the local network.
    final client = ednaClientTrustingSelfSignedServers();
    final socket = await WebSocket.connect(
      'wss://127.0.0.1:${server.port}',
      customClient: client,
    );

    expect(await socket.first, contains('Fileheader'));

    await socket.close();
    client.close(force: true);
    await server.close(force: true);
  });
}
