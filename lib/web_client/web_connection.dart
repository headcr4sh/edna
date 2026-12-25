import 'package:edna/l10n/tr.dart';
import 'dart:async';
import 'dart:convert';

import 'package:edna/input/action_emitter.dart'
    show ActionException, ActionTransport;
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/frontier/frontier_auth.dart' show AuthTransport;
import 'package:edna/data/remote_data.dart' show DataChannel;
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/network/game_state_sync.dart';
import 'package:edna/network/protocol.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:edna/preferences.dart' show preferences;
import 'package:edna/settings/settings_page.dart' show BrowserPairing;
import 'package:web_socket_channel/web_socket_channel.dart';

/// Where the browser stands with the server it was loaded from.
enum WebLinkState {
  /// Not paired (yet): the page asks for the code the server shows.
  needsPairing,

  /// Paired, connecting or reconnecting.
  connecting,

  /// The server sends the state of the game.
  connected,

  /// The server does not know this browser (any more): it was unpaired there,
  /// or the server forgot its pairings. Pairing has to be done again.
  unpaired,

  /// Paired, but the server cannot be reached; tries again.
  failed,
}

const _tokenKey = 'web.token';
const _nameKey = 'web.name';

/// Opens the WebSocket to [uri]; replaceable for tests, because only a browser
/// sets the `Origin` header by itself.
typedef WebSocketConnector = WebSocketChannel Function(Uri uri);

/// The connection of the web client to the server it was loaded from - and
/// only to that one: the address is the origin of the page. The browser is
/// paired with the code the server shows, which gets it a token; the token is
/// kept in the browser and proves who it is on every connection, see
/// `WebAuthMessage`.
class WebClientConnection extends ChangeNotifier
    implements ActionTransport, AuthTransport, BrowserPairing {
  WebClientConnection({
    required this.origin,
    final WebSocketConnector? connector,
    final http.Client? client,
    this.onGameState,
    this.retryDelay = const Duration(seconds: 3),
  }) : _connector = connector ?? WebSocketChannel.connect,
       _http = client ?? http.Client();

  /// The server: `https://host:port`.
  final Uri origin;
  final WebSocketConnector _connector;
  final http.Client _http;
  final Duration retryDelay;

  /// Told about the state of the game, `null` while the server cannot be
  /// reached.
  void Function(GameStateMessage? state)? onGameState;

  WebLinkState _state = WebLinkState.needsPairing;
  WebLinkState get state => _state;

  /// What the player should read about [state], `null` if nothing special.
  String? _message;
  String? get message => _message;

  /// What the server calls itself.
  String? serverName;

  /// What this browser is called to the server.
  String _name = 'Web browser';
  @override
  String get deviceName => _name;

  String? _token;

  /// What this browser proves it was paired by, `null` before pairing.
  String? get token => _token;
  WebSocketChannel? _channel;
  final GameStateReceiver _gameState = GameStateReceiver();
  bool _closed = false;
  int _generation = 0;
  final ValueNotifier<AuthStateMessage?> _authState =
      ValueNotifier<AuthStateMessage?>(null);

  void _set(final WebLinkState state, [final String? message]) {
    _state = state;
    _message = message;
    notifyListeners();
  }

  /// Loads what a previous visit stored and connects if the browser was paired.
  Future<void> start() async {
    final prefs = await preferences();
    _token = prefs.getString(_tokenKey);
    _name = prefs.getString(_nameKey) ?? _name;
    if (_token == null) {
      _set(WebLinkState.needsPairing);
    } else {
      _set(WebLinkState.connecting);
      unawaited(_connectWhileOpen(++_generation));
    }
  }

  /// Pairs this browser with the server using [code], and connects. Returns
  /// `null` on success, otherwise what the player should read.
  Future<String?> pair(final String code, final String name) async {
    final deviceName = name.trim().isEmpty ? _name : name.trim();
    try {
      final response = await _http
          .post(
            origin.replace(path: Protocol.webPairPath),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'code': code.trim(), 'name': deviceName}),
          )
          .timeout(const Duration(seconds: 10));
      final body = _jsonOf(response.body);
      switch (response.statusCode) {
        case 200:
          final token = body?['token'];
          if (token is! String) return tr('The server sent no token.');
          final prefs = await preferences();
          await prefs.setString(_tokenKey, token);
          await prefs.setString(
            _nameKey,
            body?['name'] as String? ?? deviceName,
          );
          _token = token;
          _name = body?['name'] as String? ?? deviceName;
          serverName = body?['serverName'] as String?;
          _set(WebLinkState.connecting);
          unawaited(_connectWhileOpen(++_generation));
          return null;
        case 409:
          return tr(
            'The server is not in pairing mode. Open the preferences of '
            'E.D.N.A. on the server and choose "Pair new device".',
          );
        case 403:
          return switch (body?['error']) {
            'wrong_code' =>
              body?['attemptsLeft'] == 0
                  ? tr(
                      'Wrong code. Pairing mode ended: start it again on the '
                      'server.',
                    )
                  : tr('Wrong code. {count} attempts left.', {
                      'count': body?['attemptsLeft'],
                    }),
            _ => tr('The server refused this page.'),
          };
        default:
          return tr('The server answered {status}.', {
            'status': response.statusCode,
          });
      }
    } on Object catch (error) {
      return tr('Could not reach the server: {error}', {'error': error});
    }
  }

  static Map<String, Object?>? _jsonOf(final String text) {
    try {
      final decoded = jsonDecode(text);
      return decoded is Map<String, Object?> ? decoded : null;
    } on Object {
      return null;
    }
  }

  /// Forgets the pairing in this browser (the server keeps listing it until it
  /// is unpaired there) and asks for the code again.
  @override
  Future<void> forget() async {
    _generation++;
    final prefs = await preferences();
    await prefs.remove(_tokenKey);
    _token = null;
    _channel?.sink.close();
    _channel = null;
    _authState.value = null;
    onGameState?.call(null);
    _data.failAll(tr('The connection to the server was lost.'));
    _set(WebLinkState.needsPairing);
  }

  /// Renames this browser; the server is told.
  @override
  Future<void> rename(final String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty) return;
    _name = normalized;
    final prefs = await preferences();
    await prefs.setString(_nameKey, normalized);
    _channel?.sink.add(DeviceNameMessage(normalized, os: 'web').encode());
    notifyListeners();
  }

  Future<void> _connectWhileOpen(final int generation) async {
    var delay = retryDelay;
    while (!_closed && generation == _generation && _token != null) {
      var gotMessage = false;
      WebSocketChannel? channel;
      try {
        channel = _connector(
          Uri(
            scheme: 'wss',
            host: origin.host,
            port: origin.hasPort ? origin.port : null,
            path: '/',
            queryParameters: GameStateSync.query,
          ),
        );
        _channel = channel;
        await channel.ready;
        channel.sink.add(WebAuthMessage(_token!).encode());
        channel.sink.add(DeviceNameMessage(_name, os: 'web').encode());
        channel.sink.add(_gameState.request());
        final done = Completer<void>();
        channel.stream.listen(
          (final message) {
            if (!gotMessage) {
              gotMessage = true;
              delay = retryDelay;
              _set(WebLinkState.connected);
            }
            _handleMessage(message);
          },
          onDone: done.complete,
          onError: (final Object _) => done.complete(),
          cancelOnError: true,
        );
        await done.future;
      } on Object catch (error) {
        debugPrint('E.D.N.A. web client: connection failed: $error');
      }
      if (generation != _generation) return;
      _channel = null;
      _authState.value = null;
      onGameState?.call(null);
      _data.failAll(tr('The connection to the server was lost.'));
      if (channel?.closeCode == Protocol.unpairedCloseCode) {
        // The server does not know this browser: the token is of no use.
        final prefs = await preferences();
        await prefs.remove(_tokenKey);
        _token = null;
        _set(
          WebLinkState.unpaired,
          tr(
            'This browser is not paired with the server (any more). Pair it '
            'again.',
          ),
        );
        return;
      }
      _set(
        gotMessage ? WebLinkState.connecting : WebLinkState.failed,
        gotMessage ? null : tr('The server cannot be reached. Trying again…'),
      );
      await Future<void>.delayed(delay);
      if (delay < const Duration(seconds: 15)) delay *= 2;
    }
  }

  void _handleMessage(final Object? message) {
    if (message is! String) return;
    if (GameStateReceiver.isDelta(message)) {
      final json = _gameState.apply(message);
      if (json == null) {
        _channel?.sink.add(_gameState.request());
      } else if (GameStateMessage.fromJson(json) case final state?) {
        onGameState?.call(state);
      }
      return;
    }
    final name = DeviceNameMessage.tryDecode(message);
    if (name != null) {
      serverName = name.name;
      notifyListeners();
      return;
    }
    final state = GameStateMessage.tryDecode(message);
    if (state != null) {
      onGameState?.call(state);
      return;
    }
    final result = DataResultMessage.tryDecode(message);
    if (result != null) {
      _data.complete(result.id, data: result.data, error: result.error);
      return;
    }
    if (GalaxyCellsMessage.tryDecode(message) case final update?) {
      GalaxyCellChanges.remote.publish(update.cells);
      GalaxyCellChanges.remote.publishScans(update.scans);
      if (update.edsmSystem case final system?) {
        GalaxyCellChanges.remote.publishEdsmChange(system);
      }
      if (update.visitsChanged) GalaxyCellChanges.remote.publishVisits();
      return;
    }
    final auth = AuthStateMessage.tryDecode(message);
    if (auth != null) _authState.value = auth;
  }

  void close() {
    _closed = true;
    _generation++;
    _channel?.sink.close();
    _http.close();
  }

  // ActionTransport and AuthTransport.

  @override
  bool get isConnected => _state == WebLinkState.connected && _channel != null;

  @override
  Listenable? get changes => this;

  @override
  Listenable? get authChanges => Listenable.merge([this, _authState]);

  @override
  AuthStateMessage? get authState => _authState.value;

  final DataChannel _data = DataChannel();

  /// Asks the server to fetch data of the internet, see `RemoteData.remote`.
  Future<Object?> fetchData(
    final DataKind kind,
    final Map<String, Object?> params,
  ) => _data.request((final id) {
    if (!isConnected) throw Exception(tr('No connection to the server.'));
    _channel!.sink.add(DataRequestMessage(id, kind, params).encode());
  }, timeout: kind.requestTimeout);

  @override
  Future<void> send(final GameAction action) =>
      _send(KeyPressMessage(action).encode(), action.label);

  /// Asks the server about the planned route, see `PlannerCommands`.
  Future<void> sendPlanner(final PlannerRequestMessage request) =>
      _send(request.encode(), tr('the route request'));

  /// Asks the server about the bookmarks, see `BookmarkCommands`.
  Future<void> sendBookmark(final BookmarkRequestMessage request) =>
      _send(request.encode(), tr('the bookmark request'));

  /// Asks the server about the colonisation state, see
  /// `ColonisationCommands`.
  Future<void> sendColonisation(final ColonisationRequestMessage request) =>
      _send(request.encode(), tr('the colonisation request'));

  /// Asks the server about hostile commanders and friends, see
  /// `HostileCommands`.
  Future<void> sendHostile(final HostileRequestMessage request) =>
      _send(request.encode(), tr('the commander request'));

  @override
  Future<void> requestLogin() => _send(
    const AuthRequestMessage(AuthRequest.login).encode(),
    tr('the login'),
  );

  @override
  Future<void> requestLogout() => _send(
    const AuthRequestMessage(AuthRequest.logout).encode(),
    tr('the logout'),
  );

  Future<void> _send(final String message, final String what) async {
    final channel = _channel;
    if (channel == null || !isConnected) {
      throw ActionException(tr('No connection to the E.D.N.A. server.'));
    }
    try {
      channel.sink.add(message);
    } on Object catch (error) {
      throw ActionException(
        tr('Could not send {what} to the E.D.N.A. server: {error}', {
          'what': what,
          'error': error,
        }),
      );
    }
  }
}
