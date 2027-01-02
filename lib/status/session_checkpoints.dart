import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, FileSystemException;
import 'dart:math' as math;

import 'package:crypto/crypto.dart' show sha256;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/visited_systems.dart' show VisitedSystems;
import 'package:edna/player_journal/journal_consumer.dart';
import 'package:edna/player_journal/journal_log_file.dart'
    show currentJournalLogFile;
import 'package:edna/player_journal/player_journal.dart'
    show JournalPosition, PlayerJournalEventRecord;
import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show LocalPlayerJournalEventRecordSource;
import 'package:edna/player_journal/telepresence.dart' show JournalTelepresence;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart' show ednaVersion;

typedef _Checkpoint = ({
  JournalPosition position,
  bool remote,
  Map<String, String> states,
});

/// Lets the session and the uploads go on after a restart from where they
/// were in the journal: saves what they made of it together with the position,
/// and reads on from there. What was read is not read again.
///
/// The position is not the one of the journal import: each belongs to what is
/// saved with it. At the start the import goes no further than here, and gets
/// the rest from the session: no byte is read twice, whichever is ahead. Without a checkpoint which fits - a new log, a new version
/// of E.D.N.A., anything unexpected - the newest log is read from its start.
class SessionCheckpoints {
  SessionCheckpoints({
    final VisitedSystems? store,
    final SessionStorage? session,
    this.delay = const Duration(seconds: 2),
  }) : _store = store ?? VisitedSystems.instance,
       _session = session ?? SessionStorage();

  static final SessionCheckpoints instance = SessionCheckpoints();

  /// Counts up whenever a [JournalConsumer] says something else than before.
  static const int format = 3;

  /// Under which the position is saved, next to the names of the consumers.
  static const String _head = 'position';

  final VisitedSystems _store;
  final SessionStorage _session;

  /// How long after an event it is saved, with those which follow it.
  final Duration delay;

  _Checkpoint? _found;

  List<JournalConsumer> _consumers = const [];
  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  Timer? _timer;
  Future<void>? _writing;
  var _crew = JournalTelepresence();
  JournalPosition? _position;

  /// What is in the database, `null` if that is not known.
  Map<String, String>? _saved;

  /// Looks for a checkpoint of the newest log in [directory], for the next
  /// [follow]. Returns where that is going to begin: in the newest log at the
  /// checkpoint, or else at its start; `null` if there is no log.
  ///
  /// What comes after it is read by the session alone, which hands it to the
  /// import: see `VisitedSystems.importAtStartup`, which has the rest.
  Future<JournalPosition?> load(final Directory directory) async {
    _found = null;
    final newest = await currentJournalLogFile(playerJournalPath: directory);
    if (newest == null) return null;
    try {
      _found = await _checkpointOf(newest);
    } on Object catch (error, stack) {
      _tell('No checkpoint of the session can be read', error, stack);
    }
    return _found?.position ?? (path: newest.path, end: 0);
  }

  Future<_Checkpoint?> _checkpointOf(final File log) async {
    final states = _store.readCheckpoint();
    final head = states.remove(_head);
    if (head == null) return null;
    final json = jsonDecode(head) as Map;
    final end = json['end'] as int;
    if (json['format'] != format ||
        json['edna'] != ednaVersion ||
        json['file'] != log.path ||
        end <= 0 ||
        await log.length() < end ||
        json['fingerprint'] != await _fingerprint(log, end)) {
      return null;
    }
    return (
      position: (path: log.path, end: end),
      remote: json['remote'] == true,
      states: states,
    );
  }

  /// Tells whether [file] still begins with the [end] bytes which were read,
  /// by the first and the last of them: one which was replaced has others.
  static Future<String> _fingerprint(final File file, final int end) async {
    const size = 1024;
    final handle = await file.open();
    try {
      final first = await handle.read(math.min(size, end));
      await handle.setPosition(math.max(0, end - size));
      final last = await handle.read(math.min(size, end));
      return sha256.convert([...first, ...last]).toString();
    } finally {
      await handle.close();
    }
  }

  /// Has the [consumers] follow [source]: from the checkpoint found, if it
  /// fits, or else from the start of the newest log.
  void follow(
    final LocalPlayerJournalEventRecordSource source,
    final List<JournalConsumer> consumers,
  ) {
    stop();
    _consumers = consumers;
    _crew = JournalTelepresence();
    for (final consumer in consumers) {
      consumer.listenTo(source);
    }
    final found = _found;
    _found = null;
    if (found != null &&
        found.position.path.startsWith(source.directory.path) &&
        consumers.every((c) => found.states.containsKey(c.checkpointName))) {
      try {
        for (final consumer in consumers) {
          consumer.resume(jsonDecode(found.states[consumer.checkpointName]!));
        }
        source.resumeAt(found.position, remote: found.remote);
        _crew.active = found.remote;
        _position = found.position;
      } on Object catch (error, stack) {
        _tell('The session cannot go on from its checkpoint', error, stack);
        for (final consumer in consumers) {
          consumer.listenTo(source);
        }
      }
    }
    // After the consumers: they have the event when it is saved.
    _subscription = source.stream().listen((record) {
      _crew.ignores(record.rawJson);
      _position = record.position;
      _timer ??= Timer(delay, () => unawaited(save()));
    }, onError: (_) {});
  }

  void stop() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _timer?.cancel();
    _timer = null;
    _consumers = const [];
    _position = null;
    _saved = null;
  }

  /// Saves where the consumers are now.
  Future<void> save() async {
    _timer?.cancel();
    _timer = null;
    // Events reach the listeners one after the other, all of them before the
    // next timer: let those under way arrive.
    await Future<void>.delayed(Duration.zero);
    while (_writing != null) {
      await _writing;
    }
    final position = _position;
    if (position == null || _consumers.isEmpty) return;
    if (_session.isLoading) {
      _timer ??= Timer(delay, () => unawaited(save()));
      return;
    }
    await (_writing = _write(position).whenComplete(() => _writing = null));
  }

  Future<void> _write(final JournalPosition position) async {
    final before = _saved;
    try {
      // All of them without a pause: of the same event.
      final states = {
        for (final consumer in _consumers)
          consumer.checkpointName: jsonEncode(consumer.toCheckpoint()),
      };
      final remote = _crew.active;
      final queues = [
        for (final consumer in _consumers)
          if (consumer is JournalQueue) consumer.saveQueue(),
      ];
      // First what waits to be sent, then how far the journal is read: the
      // other way round, a crash in between would lose it.
      await Future.wait(queues);
      final now = {
        _head: jsonEncode({
          'format': format,
          'edna': ednaVersion,
          'file': position.path,
          'end': position.end,
          'fingerprint': await _fingerprint(File(position.path), position.end),
          'remote': remote,
        }),
        ...states,
      };
      _saved = null;
      await _store.writeCheckpoint({
        for (final MapEntry(:key, :value) in now.entries)
          if (before?[key] != value) key: value,
      }, anew: before == null);
      if (_consumers.isNotEmpty) _saved = now;
    } on Object catch (error, stack) {
      _tell('The session cannot be saved', error, stack);
    }
  }

  static void _tell(
    final String what,
    final Object error,
    final StackTrace stack,
  ) => app.log(
    what,
    name: 'Checkpoint',
    level: error is FileSystemException ? 800 : 900,
    error: error,
    stackTrace: stack,
  );
}
