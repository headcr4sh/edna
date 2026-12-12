import 'dart:convert' show jsonEncode;

import 'package:http/http.dart' show Client, Request, Response;
import 'package:http/testing.dart' show MockClient;

/// The Frontier Auth service as E.D.N.A. meets it: token requests are answered
/// with [tokens] - one answer after the other, the last one lasting - or with
/// [tokenError] once [tokenStatus] says Frontier refuses, `/me` with [user].
///
/// [client] hands out the connection to hand to `FrontierOAuth`, [received]
/// lists what was asked of it.
class FakeFrontier {
  FakeFrontier({
    final List<Map<String, Object?>> tokens = const <Map<String, Object?>>[
      <String, Object?>{
        'access_token': 'at-1',
        'refresh_token': 'rt-1',
        // 2100-01-01, so that a session answered with it is fresh.
        'expiry': 4102444800,
      },
    ],
    this.user,
    this.tokenStatus = 200,
    this.tokenError,
    this.tokenErrorDescription,
    this.tokenHeaders = const {},
    this.tokenGate,
  }) : _tokens = [...tokens];

  /// Token requests are answered only once it completes, if given: what
  /// happens while Frontier is still busy with one.
  final Future<void>? tokenGate;

  final List<Map<String, Object?>> _tokens;
  final Map<String, Object?>? user;
  final int tokenStatus;
  final String? tokenError;
  final String? tokenErrorDescription;

  /// Headers of a refused token request, e.g. `retry-after`.
  final Map<String, String> tokenHeaders;

  /// The requests this fake has answered, in order.
  final List<Request> received = [];

  /// The bodies of the token requests this fake answered.
  List<Map<String, String>> get tokenRequests => received
      .where((final request) => request.url.path == '/token')
      .map((final request) => request.bodyFields)
      .toList();

  Client client() => MockClient((final Request request) async {
    received.add(request);
    switch (request.url.path) {
      case '/token':
        await tokenGate;
        if (tokenStatus == 200) {
          return Response(
            jsonEncode(
              _tokens.isEmpty ? const <String, Object?>{} : _tokens.removeAt(0),
            ),
            200,
            headers: _jsonHeaders,
          );
        }
        return Response(
          jsonEncode(<String, Object?>{
            'error': tokenError ?? 'server_error',
            'error_description': tokenErrorDescription,
          }),
          tokenStatus,
          headers: {..._jsonHeaders, ...tokenHeaders},
        );
      case '/me':
        final me = user;
        return me == null
            ? Response('', 403)
            : Response(jsonEncode(me), 200, headers: _jsonHeaders);
    }
    return Response('', 404);
  });

  static const Map<String, String> _jsonHeaders = {
    'content-type': 'application/json',
  };
}

/// The account details Frontier answers `/me` with - which carry far more of
/// the player than E.D.N.A. has any business with.
Map<String, Object?> frontierAccount() => <String, Object?>{
  'customer_id': '4711',
  'firstname': 'Hull',
  'lastname': 'Serena',
  'email': 'private@example.com',
  'customer': <String, Object?>{'address': 'Nowhere 1, Nowhere'},
};
