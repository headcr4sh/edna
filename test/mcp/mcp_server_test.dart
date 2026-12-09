import 'dart:convert';
import 'dart:io';

import 'package:edna/mcp/mcp_server.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _state() => {
  'running': true,
  'loading': false,
  'status': {
    'online': true,
    'flags': ['docked'],
  },
  'cmdr': {'name': 'Jameson'},
  'cargo': {'count': 4},
  'journal': {
    'Location': {'event': 'Location', 'StarSystem': 'Shinrarta Dezhra'},
  },
  'sections': {
    'missions': {'active': <Object?>[]},
  },
};

Map<String, Object?> _rpc(
  final String method, [
  final Map<String, Object?>? params,
]) => {'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': ?params};

void main() {
  final mcp = McpServer(state: _state);

  Object? text(final Map<String, Object?>? answer) {
    final result = answer!['result']! as Map<String, Object?>;
    final content = (result['content']! as List).single as Map;
    return result['isError'] == true
        ? null
        : jsonDecode(content['text'] as String);
  }

  group('protocol', () {
    test('initializes with a version both understand', () {
      final result =
          mcp.handle(
                _rpc('initialize', {'protocolVersion': '2025-03-26'}),
              )!['result']!
              as Map;
      expect(result['protocolVersion'], '2025-03-26');
      expect((result['capabilities'] as Map).keys, ['tools']);
      final newer =
          mcp.handle(
                _rpc('initialize', {'protocolVersion': '2099-01-01'}),
              )!['result']!
              as Map;
      expect(newer['protocolVersion'], McpServer.protocolVersions.first);
    });

    test('notifications get no answer, unknown methods an error', () {
      expect(
        mcp.handle({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
        isNull,
      );
      expect((mcp.handle(_rpc('nope'))!['error']! as Map)['code'], -32601);
      expect((mcp.handle('[]')!['error']! as Map)['code'], -32600);
    });

    test('lists read-only tools', () {
      final tools =
          ((mcp.handle(_rpc('tools/list'))!['result']! as Map)['tools']!
                  as List)
              .cast<Map<String, Object?>>();
      expect(tools.map((t) => t['name']), [
        'get_game_state',
        'get_data',
        'get_journal_event',
      ]);
      for (final t in tools) {
        expect((t['annotations']! as Map)['readOnlyHint'], isTrue);
      }
    });

    test('tells the game state and its parts', () {
      final overview =
          text(mcp.handle(_rpc('tools/call', {'name': 'get_game_state'})))!
              as Map;
      expect(overview['cmdr'], {'name': 'Jameson'});
      expect(overview['data'], ['cargo', 'missions']);
      expect(overview['journalEvents'], ['Location']);
      expect(overview.containsKey('journal'), isFalse);
      expect(
        text(
          mcp.handle(
            _rpc('tools/call', {
              'name': 'get_data',
              'arguments': {'name': 'missions'},
            }),
          ),
        ),
        {'active': <Object?>[]},
      );
      expect(
        (text(
              mcp.handle(
                _rpc('tools/call', {
                  'name': 'get_journal_event',
                  'arguments': {'event': 'Location'},
                }),
              ),
            )!
            as Map)['StarSystem'],
        'Shinrarta Dezhra',
      );
      for (final call in [
        {
          'name': 'get_data',
          'arguments': {'name': 'system'},
        },
        {
          'name': 'get_data',
          'arguments': {'name': 'secrets'},
        },
        {
          'name': 'get_journal_event',
          'arguments': {'event': 'Died'},
        },
        {'name': 'press_key'},
      ]) {
        expect(text(mcp.handle(_rpc('tools/call', call))), isNull);
      }
    });
  });

  test('reads the state of this instance by default', () {
    final overview =
        text(
              McpServer().handle(
                _rpc('tools/call', {'name': 'get_game_state'}),
              ),
            )!
            as Map;
    expect(overview['running'], isA<bool>());
    expect((overview['status']! as Map)['flags'], isA<List<Object?>>());
  });

  group('http', () {
    late McpServer server;
    late Uri url;
    final client = HttpClient();

    setUp(() async {
      server = McpServer(state: _state);
      await server.configure(enabled: true, token: 'secret', port: 0);
      url = server.url!;
    });
    tearDown(() => server.stop());

    Future<(int, String)> post(
      final Object? body, {
      final String? token = 'secret',
      final String? origin,
      final String method = 'POST',
      final Uri? to,
    }) async {
      final request = await client.openUrl(method, to ?? url);
      if (token != null) {
        request.headers.set('authorization', 'Bearer $token');
      }
      if (origin != null) request.headers.set('origin', origin);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close();
      return (response.statusCode, await utf8.decodeStream(response));
    }

    test('listens on this computer alone', () {
      expect(url.host, '127.0.0.1');
      expect(url.path, '/mcp');
    });

    test('answers with the token', () async {
      final (status, body) = await post(_rpc('ping'));
      expect(status, 200);
      expect(jsonDecode(body), {'jsonrpc': '2.0', 'id': 1, 'result': {}});
      final (accepted, _) = await post({
        'jsonrpc': '2.0',
        'method': 'notifications/initialized',
      });
      expect(accepted, 202);
    });

    test('refuses everybody else', () async {
      expect((await post(_rpc('ping'), token: null)).$1, 401);
      expect((await post(_rpc('ping'), token: 'secreT')).$1, 401);
      expect((await post(_rpc('ping'), token: 'secret2')).$1, 401);
      expect(
        (await post(_rpc('ping'), origin: 'https://evil.example')).$1,
        403,
      );
      expect(
        (await post(_rpc('ping'), origin: 'http://localhost:3000')).$1,
        200,
      );
      expect((await post(null, method: 'GET')).$1, 405);
      expect(
        (await post(_rpc('ping'), to: url.replace(path: '/other'))).$1,
        404,
      );
    });

    test('a new token shuts out the old one; off is off', () async {
      await server.configure(enabled: true, token: 'new', port: 0);
      expect((await post(_rpc('ping'))).$1, 401);
      expect((await post(_rpc('ping'), token: 'new')).$1, 200);
      await server.configure(enabled: false, token: 'new');
      expect(server.url, isNull);
      await expectLater(post(_rpc('ping'), token: 'new'), throwsA(anything));
    });
  });
}
