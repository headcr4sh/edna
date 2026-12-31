import 'dart:io';

import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The game starting and stopping while E.D.N.A. runs, and E.D.N.A. starting
/// while the game runs or after it stopped: with real log files, the real
/// source and the session, as the app has them.
void main() {
  late Directory dir;
  late SessionStorage session;
  LocalPlayerJournalEventRecordSource? source;

  // What the process list and the status file say; the game runs unless a
  // test says otherwise.
  bool? processRuns = true;
  var statusStale = false;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna-start-stop-');
    session = SessionStorage();
    processRuns = true;
    statusStale = false;
    GameWatch.processCheck = () async => processRuns;
    GameWatch.statusStale = () => statusStale;
    GameWatch.interval = const Duration(milliseconds: 100);
  });

  tearDown(() {
    session.clear();
    source?.close();
    dir.deleteSync(recursive: true);
  });

  String ts([final Duration ago = Duration.zero]) =>
      DateTime.now().toUtc().subtract(ago).toIso8601String();

  var n = 0;
  File newLog() {
    // Newer logs have later names: Journal.yyyy-mm-ddThhmmss.01.log
    final t = DateTime.now().toUtc().add(Duration(seconds: n++));
    String two(final int v) => v.toString().padLeft(2, '0');
    final name =
        'Journal.${t.year}-${two(t.month)}-${two(t.day)}T'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}.01.log';
    return File(p.join(dir.path, name))..createSync();
  }

  void write(
    final File log,
    final String event, [
    final String at = '',
  ]) => log.writeAsStringSync(
    '{"timestamp":"${at.isEmpty ? ts() : at}","event":"$event"'
    '${event == 'Fileheader' ? ',"part":1,"gameversion":"4.0","build":"x"' : ''}'
    '${event == 'Commander' ? ',"FID":"F1","Name":"Jameson"' : ''}}\n',
    mode: FileMode.append,
  );

  void startSession(final File log, [final String at = '']) {
    write(log, 'Fileheader', at);
    write(log, 'Commander', at);
    write(log, 'LoadGame', at);
  }

  void listen({final bool companions = true}) {
    source = LocalPlayerJournalEventRecordSource(
      dir,
      retryInterval: const Duration(milliseconds: 100),
      pollInterval: const Duration(milliseconds: 50),
      newFileCheckInterval: const Duration(milliseconds: 200),
      readCompanionFiles: false,
    );
    session.listenTo(source!);
  }

  /// Waits until [done], at most [limit]; notifications must tell the change.
  Future<void> until(
    final bool Function() done, {
    final Duration limit = const Duration(seconds: 5),
  }) async {
    final end = DateTime.now().add(limit);
    while (!done() && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  test(
    'a new game starts in the menu even with a previous commander',
    () async {
      final log = newLog();
      startSession(log);
      listen();
      await until(() => session.hasActiveCommander);
      expect(session.hasActiveCommander, isTrue);
      write(log, 'Shutdown');
      await until(() => !session.isGameRunning);
      expect(session.hasActiveCommander, isFalse);

      final next = newLog();
      write(next, 'Fileheader');
      await until(() => session.fileheader != null && !session.isLoading);
      expect(session.isGameRunning, isTrue);
      expect(session.hasActiveCommander, isFalse);
      write(next, 'Commander');
      await until(() => session.hasActiveCommander);
      expect(session.hasActiveCommander, isTrue);
    },
  );

  /// Whether listeners were told about the game running as [running].
  Future<bool> told(final bool running) async {
    var seen = false;
    void check() {
      if (!session.isLoading && session.isGameRunning == running) seen = true;
    }

    session.addListener(check);
    check();
    await until(() => seen);
    session.removeListener(check);
    return seen;
  }

  test('E.D.N.A. first, no journal yet; the game starts and stops', () async {
    listen();
    expect(await told(false), isTrue, reason: 'no game at first');
    final log = newLog();
    startSession(log);
    expect(await told(true), isTrue, reason: 'the game started');
    expect(session.commander?.name, 'Jameson');
    write(log, 'Shutdown');
    expect(await told(false), isTrue, reason: 'the game stopped');
  });

  test(
    'E.D.N.A. first, the last session ended; the game starts again',
    () async {
      final old = newLog();
      startSession(old, ts(const Duration(days: 1)));
      write(old, 'Shutdown', ts(const Duration(days: 1)));
      listen();
      expect(await told(false), isTrue, reason: 'the old session ended');

      final log = newLog();
      startSession(log);
      expect(await told(true), isTrue, reason: 'the game started');
      write(log, 'Shutdown');
      expect(await told(false), isTrue, reason: 'the game stopped');

      // And once more.
      final again = newLog();
      startSession(again);
      expect(await told(true), isTrue, reason: 'the game started again');
    },
  );

  test('the game first: E.D.N.A. starts during a session', () async {
    final log = newLog();
    startSession(log);
    listen();
    expect(await told(true), isTrue, reason: 'the game runs');
    write(log, 'Shutdown');
    expect(await told(false), isTrue, reason: 'the game stopped');
    final next = newLog();
    startSession(next);
    expect(await told(true), isTrue, reason: 'the game started again');
  });

  test('E.D.N.A. first, the game never ran on this machine', () async {
    dir.deleteSync(recursive: true);
    listen();
    expect(await told(false), isTrue, reason: 'no game at first');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    dir.createSync(recursive: true);
    final log = newLog();
    startSession(log);
    expect(await told(true), isTrue, reason: 'the game started');
  });

  test('the game crashed: a new session goes on in a new log', () async {
    final crashed = newLog();
    startSession(crashed);
    listen();
    expect(await told(true), isTrue);
    final next = newLog();
    startSession(next);
    await until(() => source!.activeFile == next.path);
    expect(source!.activeFile, next.path);
    expect(session.isGameRunning, isTrue);
    write(next, 'Shutdown');
    expect(await told(false), isTrue, reason: 'the new session stopped');
  });

  test('a crashed game found at the start is no running game', () async {
    final crashed = newLog();
    startSession(crashed, ts(const Duration(hours: 3)));
    processRuns = false;
    statusStale = true;
    listen();
    expect(await told(false), isTrue, reason: 'the game is gone');
    // It is started again.
    processRuns = true;
    statusStale = false;
    final log = newLog();
    startSession(log);
    expect(await told(true), isTrue, reason: 'the game started again');
  });

  test('the game crashes while E.D.N.A. runs', () async {
    final log = newLog();
    startSession(log);
    listen();
    expect(await told(true), isTrue);
    processRuns = false;
    statusStale = true;
    expect(await told(false), isTrue, reason: 'the game is gone');
  });

  test('a quiet game, or a journal of another machine, is not gone', () async {
    final log = newLog();
    startSession(log);
    listen();
    expect(await told(true), isTrue);
    // Idling: no new status, but the process runs.
    statusStale = true;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(session.isGameRunning, isTrue);
    // Played elsewhere: no process here, but the status is fresh.
    statusStale = false;
    processRuns = false;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(session.isGameRunning, isTrue);
    // Nothing known about processes (e.g. macOS).
    statusStale = true;
    processRuns = null;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(session.isGameRunning, isTrue);
  });
}
