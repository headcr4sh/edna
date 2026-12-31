import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'dart:async' show Completer, Stream, Timer, unawaited;
import 'dart:io' show Directory, File, FileSystemException, WebSocket;

import 'package:edna/network/device_os.dart' show ednaOperatingSystem;
import 'package:edna/input/action_emitter.dart'
    show ActionException, ActionTransport;
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/frontier/frontier_auth.dart' show AuthTransport;
import 'package:edna/data/remote_data.dart' show DataChannel;
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/network/game_state_sync.dart';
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
        KeyPressMessage,
        BookmarkRequestMessage,
        ColonisationRequestMessage,
        PlannerRequestMessage;
import 'package:edna/network/pairing.dart'
    show
        PinnedClient,
        ServerLinkState,
        pairingIssueOf,
        serverConnectionIssue,
        serverLinkState;
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:flutter/foundation.dart';

import './file_tailer.dart' show FileTailer;
import './player_journal.dart' show PlayerJournal;
import './event_record/player_journal_event_record.dart';
import './companion_files.dart' show CompanionFiles;
import 'journal_log_file.dart' as journal_log_file;
import 'journal_log_file.dart' show journalLines;
import 'telepresence.dart';

abstract class PlayerJournalEventRecordSource {
  /// Unfiltered records for the journal viewer.
  Stream<PlayerJournalEventRecord> stream();

  /// Travel, scans and docking on another pilot's ship must not move this
  /// commander in E.D.N.A. or in travel logs shared with other services.
  Stream<PlayerJournalEventRecord> commanderEvents({
    void Function(PlayerJournalEventRecord record)? onSkipped,
  }) {
    final crew = JournalTelepresence();
    return stream().where((record) {
      if (!crew.ignores(record.rawJson)) return true;
      onSkipped?.call(record);
      return false;
    });
  }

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

  /// Sources connected to a remote E.D.N.A. instance can ask it to fetch data
  /// of the internet, see `RemoteData`. Other sources cannot.
  Future<Object?> fetchData(
    final DataKind kind,
    final Map<String, Object?> params,
  ) => Future<Object?>.error(
    Exception('This source is not connected to an E.D.N.A. server.'),
  );

  /// Sources connected to a remote E.D.N.A. instance can ask it to do
  /// something about the planned route, see `PlannerCommands`.
  Future<void> sendPlanner(final PlannerRequestMessage request) =>
      Future<void>.error(
        Exception('This source is not connected to an E.D.N.A. server.'),
      );

  /// Sources connected to a remote E.D.N.A. instance can ask it to change the
  /// bookmarks, see `BookmarkCommands`.
  Future<void> sendBookmark(final BookmarkRequestMessage request) =>
      Future<void>.error(
        Exception('This source is not connected to an E.D.N.A. server.'),
      );

  /// Sources connected to a remote E.D.N.A. instance can ask it to change the
  /// colonisation state, see `ColonisationCommands`.
  Future<void> sendColonisation(final ColonisationRequestMessage request) =>
      Future<void>.error(
        Exception('This source is not connected to an E.D.N.A. server.'),
      );

  /// Sources connected to a remote E.D.N.A. instance can ask it to clear
  /// hostile commanders, see `HostileCommands`.
  Future<void> sendHostile(final HostileRequestMessage request) =>
      Future<void>.error(
        Exception('This source is not connected to an E.D.N.A. server.'),
      );

  /// Releases what the source holds open, e.g. a connection to a server. The
  /// source is not used afterwards.
  void close() {}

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

  /// Creates an event source that connects to an external WebSocket server,
  /// see [WebsocketPlayerJournalEventRecordSource.onGameState].
  ///
  /// The server has to present the certificate with [serverFingerprint], the
  /// one it was paired with, and this instance presents its own certificate
  /// which the server must know, see `EdnaTrust`.
  ///
  /// Where [host] cannot be reached, the [alternatives] - e.g. what mDNS
  /// announces for the server - are tried; [onReached] is told where the
  /// server was reached when that was not [host]:[port].
  factory PlayerJournalEventRecordSource.websocket(
    String host,
    int port, {
    required final String serverFingerprint,
    final EdnaTrust? trust,
    final void Function(GameStateMessage? state)? onGameState,
    final Iterable<({String host, int port})> Function()? alternatives,
    final void Function(String host, int port)? onReached,
  }) => WebsocketPlayerJournalEventRecordSource(
    host,
    port,
    serverFingerprint,
    trust: trust,
    onGameState: onGameState,
    alternatives: alternatives,
    onReached: onReached,
  );
}

class EmptyPlayerJournalEventRecordSource
    extends PlayerJournalEventRecordSource {
  @override
  Stream<PlayerJournalEventRecord> stream() => const Stream.empty();
}

/// Reads the player journal of a local Elite Dangerous installation.
///
/// The journal does not have to exist when E.D.N.A. starts: the game may be
/// started later. Until a journal log file appears the source keeps looking for
/// one, without blocking the app. Each game session writes a new log file.
///
/// Like EDDI's journal monitor, the source
///
/// * replays the newest log file from its start in one go - each of its
///   events marked [PlayerJournalEventRecord.replayed], the last one
///   [PlayerJournalEventRecord.endsReplay] - then follows it;
/// * moves on to the next log file after `Shutdown` or `Continued`, and also
///   when a newer log file appears without either - the game crashed or was
///   killed, and a new session started;
/// * skips lines which are not JSON (cut short by a crash, or garbled) instead
///   of giving up on the journal;
/// * reads the companion file an event announces (`Market.json` for `Market`,
///   ...) and attaches it to the record, see [companionFiles].
class LocalPlayerJournalEventRecordSource
    extends PlayerJournalEventRecordSource {
  final Directory _playerJournalPath;
  File? _currentJournalFile;
  Stream<PlayerJournalEventRecord>? _cachedStream;

  /// How long to wait before looking for a journal log file again, while the
  /// game has not written one yet or the session has ended.
  final Duration retryInterval;

  /// How long to wait at the end of the log file before reading again.
  final Duration pollInterval;

  /// How often to look for a newer log file while following one, which is
  /// how a crashed session is noticed.
  final Duration newFileCheckInterval;

  /// The companion files of the journal directory, read when their event
  /// arrives; `null` if the source does not read them.
  final CompanionFiles? companionFiles;

  @override
  String? get activeFile => _currentJournalFile?.path;

  /// The journal directory read.
  Directory get directory => _playerJournalPath;

  LocalPlayerJournalEventRecordSource(
    final Directory journalPath, {
    this.retryInterval = const Duration(seconds: 5),
    this.pollInterval = const Duration(milliseconds: 250),
    this.newFileCheckInterval = const Duration(seconds: 5),
    final bool readCompanionFiles = true,
    final CompanionFiles? companionFiles,
  }) : _playerJournalPath = journalPath,
       companionFiles =
           companionFiles ??
           (readCompanionFiles ? CompanionFiles(journalPath) : null);

  /// The journal log file currently read, waiting for one to appear if there is
  /// none. With [forceRefresh] the newest log file is looked up again.
  Future<File> currentJournalLogFile({final bool forceRefresh = false}) async {
    if (forceRefresh || _currentJournalFile == null) {
      _currentJournalFile = await _waitForJournalLogFile();
    }
    return _currentJournalFile!;
  }

  /// Waits until a journal log file exists and returns the newest one - one
  /// newer than [after], the file of the session which just ended, if given.
  Future<File> _waitForJournalLogFile({final File? after}) async {
    while (true) {
      final file = after == null
          ? await journal_log_file.currentJournalLogFile(
              playerJournalPath: _playerJournalPath,
            )
          : await journal_log_file.nextJournalLogFile(
              playerJournalPath: _playerJournalPath,
              currentJournalFile: after,
            );
      if (file != null) {
        return file;
      }
      await Future<void>.delayed(retryInterval);
    }
  }

  /// Emits the events of every game session, starting with the newest log
  /// file. A session ends with a shutdown event, the continuation of the log
  /// in another file, or a newer log file appearing; then the next log file is
  /// read - as soon as the game writes one.
  Stream<PlayerJournalEventRecord> _buildStream() async* {
    File? finished;
    while (true) {
      final journalFile = await _waitForJournalLogFile(after: finished);
      _currentJournalFile = journalFile;
      yield* _followFile(journalFile, catchUp: finished == null);
      finished = journalFile;
      _currentJournalFile = null;
    }
  }

  /// The events of [journalFile], from its start until the session ends.
  ///
  /// With [catchUp] - the file of the session running when E.D.N.A. started
  /// - what is in the file already is read in one go, and its last event is
  /// marked [PlayerJournalEventRecord.endsReplay]; then the file is followed
  /// from there.
  Stream<PlayerJournalEventRecord> _followFile(
    final File journalFile, {
    final bool catchUp = false,
  }) async* {
    var from = 0;
    if (catchUp) {
      try {
        from = await journal_log_file.endOfLastLine(journalFile);
      } on FileSystemException {
        from = 0;
      }
      PlayerJournalEventRecord? held;
      var ended = false;
      final lines = journalFile.openRead(0, from).transform(journalLines());
      await for (final (line, end) in lines) {
        final record = await _record(line, end, journalFile);
        if (record == null) continue;
        record.replayed = true;
        if (held != null) yield held;
        held = record;
        if (_endsSession(record)) {
          ended = true;
          break;
        }
      }
      if (held != null) {
        held.endsReplay = true;
        yield held;
      }
      if (ended) return;
    }
    final tailer = FileTailer(
      journalFile,
      follow: true,
      bytes: '+$from',
      bufferSize: 8192,
      readTimeout: pollInterval,
    );
    // A crashed or killed game writes no `Shutdown`: the next session just
    // starts a new log file. Once one shows up the rest of this file is read,
    // up to its current end, and the source moves on.
    var switching = false;
    final newFileCheck = Timer.periodic(newFileCheckInterval, (timer) async {
      if (switching) return;
      final newer = await journal_log_file.nextJournalLogFile(
        playerJournalPath: _playerJournalPath,
        currentJournalFile: journalFile,
      );
      if (newer == null || switching) return;
      switching = true;
      timer.cancel();
      debugPrint(
        'Journal ${journalFile.path} ended without Shutdown; '
        'continuing with ${newer.path}',
      );
      int end;
      try {
        end = await journalFile.length();
      } on FileSystemException {
        end = -1;
      }
      unawaited(tailer.cancel(pos: end));
    });
    final lines = tailer.stream().transform(journalLines(from));
    try {
      await for (final (line, end) in lines) {
        final record = await _record(line, end, journalFile);
        if (record == null) continue;
        final ends = _endsSession(record);
        if (ends) {
          // Stop the tailer first: leaving the loop waits for it to stop.
          unawaited(tailer.cancel());
        }
        yield record;
        if (ends) break;
      }
    } finally {
      newFileCheck.cancel();
      unawaited(tailer.cancel());
    }
  }

  /// The events of the last session of the game before the current file in
  /// which a commander played, from their login on; empty if there is none.
  /// Like [commanderEvents], without those of another pilot's ship.
  Future<List<PlayerJournalEventRecord>> lastSession() async {
    // Not those of the source: nobody is to take the old files for news.
    final companions = companionFiles == null
        ? null
        : CompanionFiles(_playerJournalPath);
    final files = await journal_log_file.journalLogFiles(
      playerJournalPath: _playerJournalPath,
    );
    var session = <PlayerJournalEventRecord>[];
    for (final name in files.reversed) {
      if (name.file.path == activeFile) continue;
      final part = <PlayerJournalEventRecord>[];
      try {
        final lines = name.file.openRead().transform(journalLines());
        await for (final (line, end) in lines) {
          if (await _record(line, end, name.file, companions)
              case final record?) {
            part.add(record);
          }
        }
      } on FileSystemException {
        continue;
      }
      session = [...part, ...session];
      final goesOn = part.any(
        (r) => r.event == 'Fileheader' && r.rawJson['part'] != 1,
      );
      if (goesOn) continue;
      final played = _ofLastCommander(session);
      if (played.isNotEmpty) return played;
      // Left in the main menu.
      session = [];
    }
    return _ofLastCommander(session);
  }

  static List<PlayerJournalEventRecord> _ofLastCommander(
    final List<PlayerJournalEventRecord> session,
  ) {
    final crew = JournalTelepresence();
    final events = <PlayerJournalEventRecord>[];
    String? commander;
    for (final record in session) {
      final ignored = crew.ignores(record.rawJson);
      if (record.rawJson['FID'] case final String fid
          when fid.isNotEmpty && fid != commander) {
        commander = fid;
        events.clear();
      }
      if (commander != null && !ignored) events.add(record);
    }
    return events;
  }

  static bool _endsSession(final PlayerJournalEventRecord record) =>
      record.event == PlayerJournalContinuedEventRecord.type ||
      record.event == PlayerJournalShutdownEventRecord.type;

  /// The record of [line] of [journalFile], which ends at [end], with its
  /// companion file; `null` for lines which are no event E.D.N.A. knows.
  Future<PlayerJournalEventRecord?> _record(
    final String line,
    final int end,
    final File journalFile, [
    final CompanionFiles? companions,
  ]) async {
    final record = PlayerJournalEventRecord.tryParse(line);
    if (record == null) {
      // Cut short by a crash, or garbled: skipped, and told once a file.
      if (line.trim().isNotEmpty) {
        PlayerJournalEventRecord.warnOnce(
          'malformed:${journalFile.path}',
          'Skipping malformed lines of ${journalFile.path}, the first: '
              '${line.length > 200 ? '${line.substring(0, 200)}...' : line}',
        );
      }
      return null;
    }
    // An event E.D.N.A. does not know - new with an update of the game - is
    // dropped: nothing reading the journal has to cope with it. Its name was
    // reported once when it was parsed.
    if (!record.isKnown) return null;
    record.position = (path: journalFile.path, end: end);
    await (companions ?? companionFiles)?.attach(record);
    return record;
  }

  @override
  Stream<PlayerJournalEventRecord> stream() {
    _cachedStream ??= _buildStream().asBroadcastStream();
    return _cachedStream!;
  }

  @override
  void close() {
    companionFiles?.dispose();
  }
}

/// Receives the state of the game from an E.D.N.A. server instance.
///
/// The connection is bidirectional: actions can be sent back to the server,
/// which emits the key presses on the machine Elite Dangerous runs on, and so
/// can the requests to log the player into and out of Frontier, see [send],
/// [requestLogin] and `Protocol`. Both are done on the server because that is
/// the machine the game and the login run on.
///
/// The server sends the state of the game, see [GameStateMessage], on connecting
/// and what changes from then on, see [GameStateSync]. The state is handed to [onGameState], which gets
/// `null` while the server cannot be reached. Player journal events are never
/// sent, so [stream] is empty.
class WebsocketPlayerJournalEventRecordSource
    extends PlayerJournalEventRecordSource
    implements ActionTransport, AuthTransport {
  String _host;
  int _port;
  final String _serverFingerprint;

  /// Other addresses of the server, tried when [_host] cannot be reached.
  final Iterable<({String host, int port})> Function()? _alternatives;

  /// Told where the server was reached when that was not where it was
  /// expected, so that it is tried there first next time.
  final void Function(String host, int port)? _onReached;
  final EdnaTrust _trust;
  final void Function(GameStateMessage? state)? _onGameState;
  WebSocket? _socket;
  final GameStateReceiver _gameState = GameStateReceiver();

  /// Used for every connection to this server: presents the certificate of
  /// this instance and accepts nothing but the certificate of the server this
  /// instance was paired with.
  PinnedClient? _pinned;

  /// Whether [close] was called: no connection is made or kept afterwards.
  bool _closed = false;

  /// Whether [_onGameState] was last told about a state, see [_connectWhileOpen].
  bool _hasGameState = false;
  final ValueNotifier<bool> _connected = ValueNotifier<bool>(false);
  final ValueNotifier<AuthStateMessage?> _authState =
      ValueNotifier<AuthStateMessage?>(null);
  Listenable? _authChanges;

  WebsocketPlayerJournalEventRecordSource(
    this._host,
    this._port,
    this._serverFingerprint, {
    final EdnaTrust? trust,
    this._onGameState,
    this._alternatives,
    this._onReached,
  }) : _trust = trust ?? EdnaTrust() {
    unawaited(_connectWhileOpen());
  }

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

  @override
  Future<void> sendPlanner(final PlannerRequestMessage request) =>
      _send(request.encode(), 'the route request');

  @override
  Future<void> sendBookmark(final BookmarkRequestMessage request) =>
      _send(request.encode(), 'the bookmark request');

  @override
  Future<void> sendColonisation(final ColonisationRequestMessage request) =>
      _send(request.encode(), 'the colonisation request');

  @override
  Future<void> sendHostile(final HostileRequestMessage request) =>
      _send(request.encode(), 'the hostile commander request');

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

  final DataChannel _data = DataChannel();

  /// Asks the server to fetch data of the internet for this instance, see
  /// `RemoteData.remote`.
  @override
  Future<Object?> fetchData(
    final DataKind kind,
    final Map<String, Object?> params,
  ) => _data.request(
    (final id) => _socket == null
        ? throw Exception('No connection to the E.D.N.A. server.')
        : _socket!.add(DataRequestMessage(id, kind, params).encode()),
    timeout: kind.requestTimeout,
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

  /// Player journal events are not sent to clients, see [GameStateMessage].
  @override
  Stream<PlayerJournalEventRecord> stream() => const Stream.empty();

  @override
  void close() {
    _closed = true;
    _trust.removeListener(_sendDeviceName);
    serverConnectionIssue.value = null;
    serverLinkState.value = null;
    _socket?.close();
    _socket = null;
    _pinned?.client.close(force: true);
    _pinned = null;
  }

  /// Keeps a connection to the server open until [close] is called, and
  /// reconnects after it went down.
  Future<void> _connectWhileOpen() async {
    // A version switched off talks to nobody, see `ClientVersions`.
    while (!_closed && !ExternalAccess.disabled) {
      // A failed attempt stays shown as failed while the next one is made.
      if (serverLinkState.value != ServerLinkState.failed) {
        serverLinkState.value = ServerLinkState.connecting;
      }
      try {
        final socket = await _connect();
        if (_closed) {
          await socket.close();
          break;
        }
        _socket = socket;
        _connected.value = true;
        serverLinkState.value = ServerLinkState.connected;
        _trust.addListener(_sendDeviceName);
        _lastSentName = null;
        _sendDeviceName();
        socket.add(_gameState.request());
        serverConnectionIssue.value = null;
        debugPrint(
          'Connected to generic WebSocket E.D.N.A provider at wss://$_host:$_port',
        );

        final done = Completer<void>();
        socket.listen(
          _handleMessage,
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          onError: (final Object error) {
            debugPrint('E.D.N.A. WS client error: $error');
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
        await done.future;
      } catch (e) {
        debugPrint('Websocket client connection error: $e. Retrying in 5s...');
        if (!_closed) {
          serverConnectionIssue.value = pairingIssueOf(e);
          serverLinkState.value = ServerLinkState.failed;
        }
      } finally {
        _trust.removeListener(_sendDeviceName);
        _socket?.close();
        _socket = null;
        _connected.value = false;
        if (!_closed) {
          // A connection which went down is made again right away.
          if (serverLinkState.value == ServerLinkState.connected) {
            serverLinkState.value = ServerLinkState.connecting;
          }
          // Without a connection the login state of the server is not known any
          // more, and neither is the state of the game.
          _authState.value = null;
          if (_hasGameState) {
            _hasGameState = false;
            _onGameState?.call(null);
            _data.failAll('The connection to the server was lost.');
          }
        }
      }
      if (_closed) break;
      await Future.delayed(const Duration(seconds: 5));
    }
  }

  /// Connects to the server where it was last reached, else at any of its
  /// [_alternatives]. Only the paired server gets through, wherever it is:
  /// its certificate is pinned. Throws the error of the address it was
  /// expected at if it is reached nowhere.
  Future<WebSocket> _connect() async {
    final pinned = _pinned ??= PinnedClient(
      _trust.identity,
      pinnedFingerprint: _serverFingerprint,
    )..client.connectionTimeout = const Duration(seconds: 5);
    final tried = <String>{};
    Object? firstError;
    for (final at in [(host: _host, port: _port), ...?_alternatives?.call()]) {
      if (_closed || !tried.add('${at.host}:${at.port}')) continue;
      try {
        // E.D.N.A. servers only speak TLS, and only with paired clients.
        final socket = await WebSocket.connect(
          Uri(
            scheme: 'wss',
            host: at.host,
            port: at.port,
            path: '/',
            queryParameters: GameStateSync.query,
          ).toString(),
          customClient: pinned.client,
        );
        if (at.host != _host || at.port != _port) {
          _host = at.host;
          _port = at.port;
          _onReached?.call(at.host, at.port);
        }
        return socket;
      } on Object catch (e) {
        firstError ??= e;
      }
    }
    throw firstError ?? StateError('The server has no address.');
  }

  String? _lastSentName;

  /// Tells the server what this device is called, on connecting and after a
  /// rename.
  void _sendDeviceName() {
    final socket = _socket;
    final name = _trust.deviceName;
    if (socket == null || name == _lastSentName) return;
    _lastSentName = name;
    try {
      socket.add(DeviceNameMessage(name, os: ednaOperatingSystem()).encode());
    } on Object catch (error) {
      debugPrint('E.D.N.A. WS client: could not send the device name: $error');
    }
  }

  void _handleMessage(final Object? message) {
    if (message is! String) {
      return;
    }
    if (GameStateReceiver.isDelta(message)) {
      final json = _gameState.apply(message);
      if (json == null) {
        _socket?.add(_gameState.request());
      } else if (GameStateMessage.fromJson(json) case final state?) {
        _hasGameState = true;
        _onGameState?.call(state);
      }
      return;
    }
    final serverName = DeviceNameMessage.tryDecode(message);
    if (serverName != null) {
      unawaited(
        _trust.updatePeerName(
          fingerprint: _serverFingerprint,
          name: serverName.name,
          os: serverName.os,
          isClient: false,
        ),
      );
      return;
    }
    final state = GameStateMessage.tryDecode(message);
    if (state != null) {
      _hasGameState = true;
      _onGameState?.call(state);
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
    final authState = AuthStateMessage.tryDecode(message);
    if (authState != null) {
      _authState.value = authState;
    }
    // Anything else is ignored, which includes the journal events older
    // servers send.
  }
}
