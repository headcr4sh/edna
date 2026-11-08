import 'dart:async' show Stream, StreamController;
import 'dart:io' show Directory, File, HttpClient, sleep, WebSocket;
import 'dart:math' show Random;
import 'dart:convert' show jsonDecode, utf8, LineSplitter;

import 'package:edna/input/action_emitter.dart'
    show ActionException, ActionTransport;
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/frontier/frontier_auth.dart' show AuthTransport;
import 'package:edna/network/protocol.dart'
    show AuthRequest, AuthRequestMessage, AuthStateMessage, KeyPressMessage;
import 'package:edna/network/self_signed_certificate.dart'
    show ednaClientTrustingSelfSignedServers;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart';

import './file_tailer.dart' show FileTailer;
import './player_journal.dart' show PlayerJournal;
import './event_record/player_journal_event_record.dart';
import './player_journal_event_record_codec.dart'
    show PlayerJournalEventRecordDecoder;
import 'journal_log_file.dart' as journal_log_file;

abstract class PlayerJournalEventRecordSource {
  Stream<PlayerJournalEventRecord> stream();
  String? get activeFile => null;

  /// Sources which are connected to a remote E.D.N.A. instance can send actions
  /// back to it, which is then triggered on the machine Elite Dangerous runs
  /// on. `null` for sources which are not fed by another instance.
  ActionTransport? get actionTransport => null;

  /// Sources which are connected to a remote E.D.N.A. instance can ask it to
  /// log the player into and out of Frontier and learn from it how that came
  /// out. `null` for sources which are not fed by another instance.
  AuthTransport? get authTransport => null;

  PlayerJournalEventRecordSource();

  /// Creates an event source that emits random player journal events.
  /// Only for test or demonstration purposes.
  factory PlayerJournalEventRecordSource.dummy() =>
      DummyPlayerJournalEventRecordSource();

  /// Creates an empty event source that does nothing.
  factory PlayerJournalEventRecordSource.empty() =>
      EmptyPlayerJournalEventRecordSource();

  /// Creates an event source that reads player journal events from local files.
  factory PlayerJournalEventRecordSource.local({final Directory? path}) {
    final journalPath = path ?? PlayerJournal.localJournalPath();
    if (journalPath == null) {
      return PlayerJournalEventRecordSource.empty();
    }
    return LocalPlayerJournalEventRecordSource(journalPath);
  }

  /// Creates an event source that connects to an external WebSocket server.
  factory PlayerJournalEventRecordSource.websocket(String host, int port) =>
      WebsocketPlayerJournalEventRecordSource(host, port);
}

class EmptyPlayerJournalEventRecordSource
    extends PlayerJournalEventRecordSource {
  @override
  Stream<PlayerJournalEventRecord> stream() => const Stream.empty();
}

class DummyPlayerJournalEventRecordSource
    extends PlayerJournalEventRecordSource {
  final Random _random;
  Stream<PlayerJournalEventRecord>? _cachedStream;

  DummyPlayerJournalEventRecordSource() : _random = Random(1337);

  @override
  String? get activeFile => 'assets/dummy/Journal.YYYY-MM-DDTAAAAAA.BB.log';

  @override
  Stream<PlayerJournalEventRecord> stream() {
    _cachedStream ??= _buildStream().asBroadcastStream();
    return _cachedStream!;
  }

  Stream<PlayerJournalEventRecord> _buildStream() async* {
    final fileContent = await rootBundle.loadString(
      'assets/dummy/Journal.YYYY-MM-DDTAAAAAA.BB.log',
    );
    final lines = const LineSplitter().convert(fileContent);

    var isFirst = true;

    for (final line in lines) {
      if (line.trim().isEmpty) continue;

      if (!isFirst) {
        final delayMs = 200 + _random.nextInt(10000 - 200);
        await Future.delayed(Duration(milliseconds: delayMs));
      } else {
        isFirst = false;
      }

      final jsonMap = jsonDecode(line) as Map<String, dynamic>;
      jsonMap['timestamp'] = DateTime.now().toUtc().toIso8601String();
      yield PlayerJournalEventRecord.fromJson(jsonMap);
    }
  }
}

class LocalPlayerJournalEventRecordSource
    extends PlayerJournalEventRecordSource {
  final Directory _playerJournalPath;
  File? _currentJournalFile;
  Stream<PlayerJournalEventRecord>? _cachedStream;

  @override
  String? get activeFile => _currentJournalFile?.path;

  LocalPlayerJournalEventRecordSource(final Directory journalPath)
    : _playerJournalPath = journalPath {
    assert(_playerJournalPath.existsSync());
  }

  Future<File> currentJournalLogFile({final bool forceRefresh = false}) async {
    if (forceRefresh) {
      _currentJournalFile = null;
    }

    if (_currentJournalFile != null) {
      return _currentJournalFile!;
    }
    while (_currentJournalFile == null) {
      _currentJournalFile = await journal_log_file.currentJournalLogFile(
        playerJournalPath: _playerJournalPath,
      );
      // Wait a little while before retrying...
      if (_currentJournalFile == null) {
        sleep(Duration(seconds: 5));
      }
    }
    return _currentJournalFile!;
  }

  Future<File> nextJournalLogFile(final int part) async {
    if (_currentJournalFile == null) {
      return currentJournalLogFile();
    }
    final lastFile = _currentJournalFile!;
    final lastPath = lastFile.path;
    _currentJournalFile = null;
    while (_currentJournalFile == null) {
      final possibleNextFile = await journal_log_file.nextJournalLogFile(
        playerJournalPath: _playerJournalPath,
        currentJournalFile: lastFile,
      );
      if (possibleNextFile?.path != lastPath) {
        _currentJournalFile = possibleNextFile;
      }
      // Wait a little while before retrying...
      if (_currentJournalFile == null) {
        sleep(Duration(seconds: 5));
      }
    }
    return _currentJournalFile!;
  }

  Stream<PlayerJournalEventRecord> _stream(final File journalFile) {
    final ctrl = StreamController<PlayerJournalEventRecord>();
    final tailer = FileTailer.fromStart(
      journalFile,
      follow: true,
      bufferSize: 8192,
    );
    tailer
        .stream()
        .transform(utf8.decoder)
        .transform(LineSplitter())
        .transform(PlayerJournalEventRecordDecoder())
        .forEach((record) async {
          ctrl.add(record);
          switch (record.event) {
            case PlayerJournalContinuedEventRecord.type:
              nextJournalLogFile(
                (record as PlayerJournalContinuedEventRecord).part,
              );
              await ctrl.close();
              tailer.cancel();
              break;
          }
          if (record.event == PlayerJournalShutdownEventRecord.type) {
            _currentJournalFile = null;
            await ctrl.close();
            tailer.cancel();
          }
        })
        .asStream();
    return ctrl.stream;
  }

  @override
  Stream<PlayerJournalEventRecord> stream() {
    _cachedStream ??= _buildStream().asBroadcastStream();
    return _cachedStream!;
  }

  Stream<PlayerJournalEventRecord> _buildStream() async* {
    yield* _stream(await currentJournalLogFile());
  }
}

/// Receives player journal events from an E.D.N.A. server instance.
///
/// The connection is bidirectional: actions can be sent back to the server,
/// which emits the key presses on the machine Elite Dangerous runs on, and so
/// can the requests to log the player into and out of Frontier, see [send],
/// [requestLogin] and `Protocol`. Both are done on the server because that is
/// the machine the game and the login run on; this instance only sees what the
/// server broadcasts, see [authState].
class WebsocketPlayerJournalEventRecordSource
    extends PlayerJournalEventRecordSource
    implements ActionTransport, AuthTransport {
  final String _host;
  final int _port;
  WebSocket? _socket;

  /// Used for every connection to this server: accepts its self-signed
  /// certificate, see `ednaClientTrustingSelfSignedServers`.
  HttpClient? _trustsServer;
  Stream<PlayerJournalEventRecord>? _cachedStream;
  final ValueNotifier<bool> _connected = ValueNotifier<bool>(false);
  final ValueNotifier<AuthStateMessage?> _authState =
      ValueNotifier<AuthStateMessage?>(null);

  WebsocketPlayerJournalEventRecordSource(this._host, this._port);

  /// The address of the server this source receives events from.
  String get serverAddress => '$_host:$_port';

  @override
  bool get isConnected => _connected.value;

  /// Notifies about the connection to the server going up and down and about
  /// what the server says about the login of the player, see [authState] and
  /// [ActionTransport.changes].
  @override
  Listenable? get changes => _connected;

  /// Notifies about what the server says about the login and about the
  /// connection going up and down: while disconnected [authState] is not known
  /// any more, see [ActionTransport.changes].
  @override
  Listenable? get authChanges =>
      _authChanges ??= Listenable.merge([_authState, _connected]);

  Listenable? _authChanges;

  @override
  ActionTransport? get actionTransport => this;

  @override
  AuthTransport? get authTransport => this;

  /// How far the login of the player at Frontier has come on the server, `null`
  /// while the server did not tell us anything - which includes the time while
  /// this instance is not connected to it.
  @override
  AuthStateMessage? get authState => _authState.value;

  /// Asks the server to trigger [action] for the player.
  @override
  Future<void> send(final GameAction action) =>
      _send(KeyPressMessage(action).encode(), action.label);

  /// Asks the server to log the player into Frontier, see [authState].
  @override
  Future<void> requestLogin() =>
      _send(const AuthRequestMessage(AuthRequest.login).encode(), 'the login');

  /// Asks the server to log the player out of Frontier, see [authState].
  @override
  Future<void> requestLogout() => _send(
    const AuthRequestMessage(AuthRequest.logout).encode(),
    'the logout',
  );

  /// Sends a request of this instance to the server, [what] naming it for the
  /// player.
  Future<void> _send(final String message, final String what) async {
    final socket = _socket;
    if (socket == null) {
      throw ActionException(
        'No connection to the E.D.N.A. server at $serverAddress.',
      );
    }
    try {
      socket.add(message);
    } on Object catch (error) {
      throw ActionException(
        'Could not send $what to the E.D.N.A. server at '
        '$serverAddress: $error',
      );
    }
  }

  @override
  Stream<PlayerJournalEventRecord> stream() {
    _cachedStream ??= _buildStream().asBroadcastStream();
    return _cachedStream!;
  }

  Stream<PlayerJournalEventRecord> _buildStream() async* {
    while (true) {
      StreamController<PlayerJournalEventRecord>? ctrl;
      try {
        // E.D.N.A. servers answer with HTTPS and the certificate shipped with
        // the app, see `ednaServerSecurityContext`.
        _socket = await WebSocket.connect(
          'wss://$_host:$_port',
          customClient: _trustsServer ??= ednaClientTrustingSelfSignedServers(),
        );
        _connected.value = true;
        debugPrint(
          'Connected to generic WebSocket E.D.N.A provider at wss://$_host:$_port',
        );

        ctrl = StreamController<PlayerJournalEventRecord>();

        _socket!.listen(
          (message) {
            if (message is! String) {
              return;
            }
            // What the server says about the Frontier login shares the
            // connection with the events of the player journal.
            final authState = AuthStateMessage.tryDecode(message);
            if (authState != null) {
              _authState.value = authState;
              return;
            }
            try {
              final record = PlayerJournalEventRecord.fromString(message);
              ctrl!.add(record);
            } catch (e) {
              // Ignore parse errors from network
            }
          },
          onDone: () async {
            await ctrl?.close();
          },
          onError: (error) async {
            await ctrl?.close();
          },
          cancelOnError: true,
        );

        yield* ctrl.stream;
      } catch (e) {
        debugPrint('Websocket client connection error: $e. Retrying in 5s...');
      } finally {
        await ctrl?.close();
        _socket?.close();
        _socket = null;
        _connected.value = false;
        // Without a connection the login state of the server is not known any
        // more, whatever the server had to say about it last.
        _authState.value = null;
      }
      await Future.delayed(const Duration(seconds: 5));
    }
  }
}
