import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:edna/network/state_sections.dart' show StateSections;
import 'package:edna/network/websocket_server.dart' show WebsocketServer;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart';

/// The state of the game as a server instance knows it: what
/// `GameStateMessage` carries, as JSON.
typedef McpStateSource = Map<String, Object?> Function();

/// A Model Context Protocol server, so that an AI assistant of the player
/// can read what E.D.N.A. knows about the game. Read-only: it presses no
/// keys and uploads nothing.
///
/// Off by default; only a server instance runs it, see `EdnaAppSettings`.
/// It listens on [host] alone, so only programs on this computer reach it,
/// and they need the token shown in the preferences. Requests made by web
/// pages are refused: their `Origin` would let any site the player opens
/// read the game through the browser.
///
/// The transport is the Streamable HTTP of the protocol, without streaming:
/// one JSON-RPC message per POST to [path], answered with JSON.
class McpServer extends ChangeNotifier {
  McpServer({McpStateSource? state}) : _state = state ?? _gameState;

  static final McpServer instance = McpServer();

  static const int defaultPort = 7501;
  static const String path = '/mcp';
  static final InternetAddress host = InternetAddress.loopbackIPv4;

  /// The versions of the protocol understood, newest first.
  static const List<String> protocolVersions = [
    '2025-06-18',
    '2025-03-26',
    '2024-11-05',
  ];

  final McpStateSource _state;
  HttpServer? _server;
  String _token = '';

  /// Why the server could not start, `null` if it did.
  String? error;

  /// Where clients connect, `null` while it does not run.
  Uri? get url => _server == null
      ? null
      : Uri(
          scheme: 'http',
          host: host.address,
          port: _server!.port,
          path: path,
        );

  /// Runs the server with [token] if [enabled], stops it otherwise.
  Future<void> configure({
    required final bool enabled,
    required final String token,
    final int port = defaultPort,
  }) async {
    _token = token;
    if (!enabled || token.isEmpty) return stop();
    if (_server != null && (port == 0 || _server!.port == port)) return;
    await stop();
    try {
      _server = await HttpServer.bind(host, port);
      error = null;
      _server!.listen((r) => unawaited(_serve(r)));
      debugPrint('E.D.N.A. MCP: listening on $url');
    } on SocketException catch (e) {
      error = e.osError?.message ?? e.message;
      debugPrint('E.D.N.A. MCP: could not listen on port $port: $e');
    }
    notifyListeners();
  }

  Future<void> stop() async {
    final server = _server;
    if (server == null && error == null) return;
    _server = null;
    error = null;
    await server?.close(force: true);
    notifyListeners();
  }

  static const int _maxBody = 1 << 20;

  Future<void> _serve(final HttpRequest request) async {
    final response = request.response;
    Future<void> refuse(final int status, [final String? text]) async {
      response.statusCode = status;
      if (text != null) response.write(text);
      await response.close();
    }

    if (request.uri.path != path) return refuse(HttpStatus.notFound);
    if (!_localOrigin(request.headers.value('origin'))) {
      return refuse(HttpStatus.forbidden, 'Not for web pages.');
    }
    if (!_authorized(request.headers.value(HttpHeaders.authorizationHeader))) {
      response.headers.set(HttpHeaders.wwwAuthenticateHeader, 'Bearer');
      return refuse(HttpStatus.unauthorized);
    }
    if (request.method != 'POST') {
      // No stream of messages from the server, and no sessions to end.
      response.headers.set(HttpHeaders.allowHeader, 'POST');
      return refuse(HttpStatus.methodNotAllowed);
    }
    final Object? message;
    try {
      final bytes = <int>[];
      await for (final chunk in request) {
        bytes.addAll(chunk);
        if (bytes.length > _maxBody) {
          return await refuse(HttpStatus.requestEntityTooLarge);
        }
      }
      message = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return _send(response, _error(null, -32700, 'Parse error'));
    }
    final answer = handle(message);
    if (answer == null) return refuse(HttpStatus.accepted);
    await _send(response, answer);
  }

  Future<void> _send(
    final HttpResponse response,
    final Map<String, Object?> body,
  ) async {
    response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await response.close();
  }

  /// Programs send no `Origin`; pages of this computer only to try it out.
  static bool _localOrigin(final String? origin) {
    if (origin == null) return true;
    final host = Uri.tryParse(origin)?.host;
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }

  bool _authorized(final String? header) {
    const prefix = 'Bearer ';
    if (_token.isEmpty || header == null || !header.startsWith(prefix)) {
      return false;
    }
    final given = utf8.encode(header.substring(prefix.length).trim());
    final expected = utf8.encode(_token);
    var diff = given.length ^ expected.length;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected[i] ^ (i < given.length ? given[i] : 0);
    }
    return diff == 0;
  }

  /// Answers the JSON-RPC [message]; `null` for notifications and responses,
  /// which get none.
  Map<String, Object?>? handle(final Object? message) {
    if (message is! Map<String, Object?> || message['jsonrpc'] != '2.0') {
      return _error(null, -32600, 'Invalid Request');
    }
    final id = message['id'];
    final method = message['method'];
    if (!message.containsKey('id') || method is! String) return null;
    final params = message['params'] is Map<String, Object?>
        ? message['params']! as Map<String, Object?>
        : const <String, Object?>{};
    switch (method) {
      case 'initialize':
        final asked = params['protocolVersion'];
        return _result(id, {
          'protocolVersion': protocolVersions.contains(asked)
              ? asked
              : protocolVersions.first,
          'capabilities': {'tools': <String, Object?>{}},
          'serverInfo': {
            'name': 'edna',
            'title': 'E.D.N.A.',
            'version': ednaVersion,
          },
          'instructions':
              'Read-only access to the game Elite Dangerous as E.D.N.A. reads '
              'it from the journal and status files of the game, the '
              "Companion API and the community's services. Start with "
              'get_game_state. Game time is UTC; the game calendar is 1286 '
              'years ahead.',
        });
      case 'ping':
        return _result(id, const <String, Object?>{});
      case 'tools/list':
        return _result(id, {'tools': _tools()});
      case 'tools/call':
        return _result(id, _call(params['name'], params['arguments']));
    }
    return _error(id, -32601, 'Method not found: $method');
  }

  static Map<String, Object?> _result(final Object? id, final Object? result) =>
      {'jsonrpc': '2.0', 'id': id, 'result': result};

  static Map<String, Object?> _error(
    final Object? id,
    final int code,
    final String message,
  ) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };

  /// The blocks [_data] hands out: the fixed ones and the sections.
  Map<String, Object?> _blocks(final Map<String, Object?> state) => {
    for (final name in const ['system', 'galaxy', 'cargo', 'wing', 'chat'])
      name: state[name],
    ...?(state['sections'] as Map<String, Object?>?),
  };

  static const _overview = [
    'running',
    'loading',
    'gameVersion',
    'status',
    'cmdr',
    'edServer',
  ];

  List<Map<String, Object?>> _tools() {
    final names = {
      'system',
      'galaxy',
      'cargo',
      'wing',
      'chat',
      ...StateSections.instance.names,
    }.toList()..sort();
    return [
      {
        'name': 'get_game_state',
        'title': 'Game state',
        'description':
            'Whether the game runs, the commander (name, ranks, credits, '
            'reputation), the state of the ship from Status.json (active '
            'flags, fuel, pips, legal state, destination), the status of the '
            'Frontier servers, and which data and journal events '
            'get_data and get_journal_event can return now.',
        'inputSchema': {'type': 'object', 'properties': <String, Object?>{}},
        'annotations': {'readOnlyHint': true, 'openWorldHint': false},
      },
      {
        'name': 'get_data',
        'title': 'Game data',
        'description':
            'One block of what E.D.N.A. knows, as JSON. system: the current '
            'star system and its bodies; galaxy: where the commander is and '
            'has been; cargo: the hold; wing; chat: messages of the session; '
            'the others as named, e.g. missions, ship (loadout), fleet, '
            'materials, carrier, route, mining, crime, hostiles (commanders '
            'who attacked the player, judged from the journal). Values '
            'marked as estimates are estimates.',
        'inputSchema': {
          'type': 'object',
          'properties': {
            'name': {'type': 'string', 'enum': names},
          },
          'required': ['name'],
        },
        'annotations': {'readOnlyHint': true, 'openWorldHint': false},
      },
      {
        'name': 'get_journal_event',
        'title': 'Journal event',
        'description':
            'The latest journal entry of one event type as the game wrote '
            'it, e.g. Location, Loadout, Rank, Progress, Statistics. The '
            'event types available are listed by get_game_state.',
        'inputSchema': {
          'type': 'object',
          'properties': {
            'event': {'type': 'string'},
          },
          'required': ['event'],
        },
        'annotations': {'readOnlyHint': true, 'openWorldHint': false},
      },
    ];
  }

  Map<String, Object?> _call(final Object? name, final Object? arguments) {
    final args = arguments is Map<String, Object?>
        ? arguments
        : const <String, Object?>{};
    final state = _state();
    switch (name) {
      case 'get_game_state':
        final blocks = _blocks(state);
        final journal = state['journal'] as Map<String, Object?>? ?? const {};
        return _json({
          for (final key in _overview) key: ?state[key],
          'data': [
            for (final e in blocks.entries)
              if (e.value != null) e.key,
          ],
          'journalEvents': journal.keys.toList()..sort(),
        });
      case 'get_data':
        final block = args['name'];
        final blocks = _blocks(state);
        if (block is! String || !blocks.containsKey(block)) {
          return _failure('Unknown data: $block');
        }
        return blocks[block] == null
            ? _failure('Nothing known about $block yet.')
            : _json(blocks[block]);
      case 'get_journal_event':
        final event = args['event'];
        final journal = state['journal'] as Map<String, Object?>? ?? const {};
        return event is String && journal[event] != null
            ? _json(journal[event])
            : _failure('No $event in the journal of this session.');
    }
    return _failure('Unknown tool: $name');
  }

  static Map<String, Object?> _json(final Object? value) => {
    'content': [
      {'type': 'text', 'text': jsonEncode(value)},
    ],
    'isError': false,
  };

  static Map<String, Object?> _failure(final String text) => {
    'content': [
      {'type': 'text', 'text': text},
    ],
    'isError': true,
  };
}

/// What the server sends its clients, with the flags of the status named.
Map<String, Object?> _gameState() {
  final state =
      jsonDecode(WebsocketServer().currentGameState().encode())
          as Map<String, Object?>;
  final status = PlayerJournal().status;
  state['status'] = {
    'online': status.online,
    'flags': statusFlagNames(status),
    ...status.extra,
  };
  return state;
}

/// The flags of [status] which are set, by name.
@visibleForTesting
List<String> statusFlagNames(final Status status) => [
  for (final (name, set) in [
    ('docked', status.docked),
    ('landed', status.landed),
    ('landingGearDown', status.landingGearDown),
    ('shieldsUp', status.shieldsUp),
    ('supercruise', status.supercruise),
    ('inHyperspace', status.inHyperspace),
    ('flightAssistOff', status.flightAssistOff),
    ('hardpointsDeployed', status.hardpointsDeployed),
    ('inWing', status.inWing),
    ('lightsOn', status.lightsOn),
    ('cargoScoopDeployed', status.cargoScoopDeployed),
    ('silentRunning', status.silentRunning),
    ('scoopingFuel', status.scoopingFuel),
    ('fsdMassLocked', status.fsdMassLocked),
    ('fsdCharging', status.fsdCharging),
    ('fsdCooldown', status.fsdCooldown),
    ('lowFuel', status.lowFuel),
    ('overHeating', status.overHeating),
    ('inDanger', status.inDanger),
    ('beingInterdicted', status.beingInterdicted),
    ('hudInAnalysisMode', status.hudInAnalysisMode),
    ('inTaxi', status.inTaxi),
    ('inMulticrew', status.inMulticrew),
    ('onFootInStation', status.onFootInStation),
    ('onFootOnPlanet', status.onFootOnPlanet),
    ('lowOxygen', status.lowOxygen),
    ('lowHealth', status.lowHealth),
    ('cold', status.cold),
    ('hot', status.hot),
    ('glideMode', status.glideMode),
  ])
    if (set) name,
];
