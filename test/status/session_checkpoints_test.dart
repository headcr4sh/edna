import 'dart:async' show StreamSubscription;
import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:io' show Directory, File, FileMode, Platform;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/edastro/edastro_upload.dart' show EdastroUpload;
import 'package:edna/eddn/eddn_upload.dart' show EddnUpload;
import 'package:edna/edsm/edsm_journal_upload.dart' show EdsmJournalUpload;
import 'package:edna/frontier/capi_service.dart' show CapiService;
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/inara/inara.dart' show Inara;
import 'package:edna/player_journal/journal_consumer.dart';
import 'package:edna/player_journal/journal_reader.dart' show JournalReader;
import 'package:edna/preferences.dart'
    show MemoryPreferences, debugPreferences, forgetPreferences;
import 'package:edna/player_journal/player_journal_event_record_source.dart';
import 'package:edna/status/game_state_recorder.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session_checkpoints.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import '../mock_preferences.dart';

var _second = 0;
String _line(
  final String event, [
  final Map<String, Object?> fields = const {},
]) {
  final at = DateTime.utc(2026, 12, 31, 10).add(Duration(seconds: _second++));
  return jsonEncode({
    'timestamp': '${at.toIso8601String().substring(0, 19)}Z',
    'event': event,
    ...fields,
  });
}

/// A bit of everything which is only held in memory.
List<String> _log() => [
  _line('Fileheader', {
    'part': 1,
    'language': 'English/UK',
    'Odyssey': true,
    'gameversion': '4.1.0.0',
    'build': 'r1 ',
  }),
  _line('Commander', {'FID': 'F1', 'Name': 'Jameson'}),
  _line('LoadGame', {
    'FID': 'F1',
    'Commander': 'Jameson',
    'Horizons': true,
    'Odyssey': true,
    'Ship': 'Anaconda',
    'ShipID': 3,
    'GameMode': 'Open',
    'Credits': 10,
    'gameversion': '4.1.0.0',
    'build': 'r1 ',
  }),
  _line('Rank', {
    'Combat': 1,
    'Trade': 2,
    'Explore': 3,
    'Soldier': 0,
    'Exobiologist': 0,
    'Empire': 0,
    'Federation': 0,
    'CQC': 0,
  }),
  _line('Location', {
    'Docked': false,
    'StarSystem': 'Sol',
    'SystemAddress': 10477373803,
    'StarPos': [0.0, 0.0, 0.0],
    'Body': 'Earth',
    'BodyID': 4,
    'BodyType': 'Planet',
  }),
  _line('WingJoin', {
    'Others': ['Archer'],
  }),
  _line('ReceiveText', {'From': 'Archer', 'Message': 'o7', 'Channel': 'wing'}),
  _line('DockingGranted', {
    'MarketID': 7,
    'StationName': 'Abraham Lincoln',
    'StationType': 'Orbis',
    'LandingPad': 12,
  }),
  _line('Docked', {
    'StarSystem': 'Sol',
    'SystemAddress': 10477373803,
    'MarketID': 7,
    'StationName': 'Abraham Lincoln',
    'StationType': 'Orbis',
    'StationServices': ['dock'],
  }),
  _line('Undocked', {'MarketID': 7, 'StationName': 'Abraham Lincoln'}),
  _line('StartJump', {
    'JumpType': 'Hyperspace',
    'StarSystem': 'Wolf 359',
    'SystemAddress': 42,
    'StarClass': 'M',
  }),
  _line('FSDJump', {
    'StarSystem': 'Wolf 359',
    'SystemAddress': 42,
    'StarPos': [3.875, 6.46875, -1.90625],
    'JumpDist': 7.8,
    'FuelUsed': 1.0,
    'FuelLevel': 15.0,
  }),
  _line('FSSDiscoveryScan', {
    'Progress': 0.5,
    'BodyCount': 2,
    'NonBodyCount': 1,
    'SystemName': 'Wolf 359',
    'SystemAddress': 42,
  }),
  _line('FSSSignalDiscovered', {
    'SystemAddress': 42,
    'SignalName': 'Powell High',
    'SignalType': 'StationCoriolis',
    'IsStation': true,
  }),
  _line('Scan', {
    'ScanType': 'Detailed',
    'BodyName': 'Wolf 359 1',
    'BodyID': 1,
    'Parents': [
      {'Star': 0},
    ],
    'StarSystem': 'Wolf 359',
    'SystemAddress': 42,
    'DistanceFromArrivalLS': 100.0,
    'PlanetClass': 'Icy body',
    'MassEM': 0.1,
    'Radius': 1000000.0,
    'Landable': true,
    'WasDiscovered': false,
    'WasMapped': false,
  }),
  _line('ApproachBody', {
    'StarSystem': 'Wolf 359',
    'SystemAddress': 42,
    'Body': 'Wolf 359 1',
    'BodyID': 1,
  }),
  _line('Music', {'MusicTrack': 'Exploration'}),
  _line('JoinACrew', {'Captain': 'Archer', 'Telepresence': true}),
  _line('FSDJump', {
    'StarSystem': 'Elsewhere',
    'SystemAddress': 99,
    'StarPos': [1.0, 2.0, 3.0],
  }),
  _line('QuitACrew', {'Captain': 'Archer', 'Telepresence': true}),
  _line('WingLeave'),
  _line('SendText', {'To': 'local', 'Message': 'Hello', 'Sent': true}),
];

/// Loses what it is given, as on a full disk.
class _LostPreferences extends MemoryPreferences {
  _LostPreferences(super.values);

  @override
  bool get isKept => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final session = SessionStorage();
  late Directory dir;
  late Directory journal;
  late VisitedSystems store;
  LocalPlayerJournalEventRecordSource? source;
  SessionCheckpoints? checkpoints;
  GameStateRecorder? recorder;
  StreamSubscription<Object?>? reading;
  late List<JournalConsumer> consumers;

  /// The events which were read since [start].
  var read = <String>[];

  /// How many bytes of each log the worker of the start and the session read.
  var imported = 0;
  final followed = <String, int>{};

  /// Goes on with a database of its own.
  var databases = 0;
  Future<void> openStore({final bool first = false}) async {
    if (!first) await store.close();
    final file = File('${dir.path}/galaxy${databases++}.db');
    store = VisitedSystems(file: () => file);
  }

  setUp(() async {
    mockPreferences();
    await EdnaAppSettings().initialize();
    dir = Directory.systemTemp.createTempSync('edna_checkpoints');
    journal = Directory('${dir.path}/journal')..createSync();
    await openStore(first: true);
    visitedSystemsFile = () => store.databaseFile;
    JournalReader.debugOnRead = (file, bytes) =>
        followed.update(file.path, (n) => n + bytes, ifAbsent: () => bytes);
    GameWatch.processCheck = () async => null;
    consumers = [
      Inara(),
      EdsmJournalUpload.instance,
      EddnUpload.instance,
      EdastroUpload.instance,
      session,
      CapiService.instance,
    ];
  });

  Future<void> stop({final bool commit = true}) async {
    checkpoints?.stop();
    checkpoints = null;
    if (commit) await recorder?.commit();
    recorder?.stop();
    recorder = null;
    await reading?.cancel();
    reading = null;
    source?.close();
    source = null;
    Inara().stop();
    EdsmJournalUpload.instance.stop();
    EddnUpload.instance.stop();
    EdastroUpload.instance.stop();
    CapiService.instance.stop();
    session.clear();
  }

  tearDown(() async {
    JournalReader.debugOnRead = null;
    await stop();
    await store.close();
    dir.deleteSync(recursive: true);
  });

  /// Starts E.D.N.A. as `main` does, and waits until it has read the journal.
  /// [between] is done when it is clear who reads what.
  Future<void> start({final void Function()? between}) async {
    read = [];
    imported = 0;
    followed.clear();
    final checks = checkpoints = SessionCheckpoints(
      store: store,
      session: session,
      delay: const Duration(hours: 1),
    );
    final begin = await checks.load(journal);
    between?.call();
    await VisitedSystems.importAtStartup(
      journal,
      onBytes: (p) => imported = p.bytes,
      until: begin,
    );
    recorder = GameStateRecorder(
      session: session,
      store: store,
      status: () => null,
      onStatus: (_) {},
    )..start();
    final from = source = LocalPlayerJournalEventRecordSource(journal);
    checks.follow(from, consumers);
    reading = from.stream().listen((r) => read.add('${r.rawJson['event']}'));
    for (var i = 0; i < 1000 && session.isLoading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(session.isLoading, isFalse);
    // The listeners after the session have the last event, too.
    await Future<void>.delayed(Duration.zero);
  }

  /// Leaves as the app does when it is closed.
  Future<void> quit() async {
    await recorder!.commit(all: true);
    await checkpoints!.save();
    await stop();
  }

  /// Everything there is to save, and what of it is shown from `galaxy.db`.
  Map<String, Object?> state() {
    final json =
        jsonDecode(
              jsonEncode({
                for (final c in consumers) c.checkpointName: c.toCheckpoint(),
                'cmdr': session.cmdr?.toJson(),
                'ship': session.ship?.toJson(),
              }),
            )
            as Map<String, Object?>;
    // The entries of the feed are numbered as long as the app runs.
    for (final part in (json['session']! as Map).values) {
      if (part case {'entries': final List<Object?> entries, 'nextId': _}) {
        part.remove('nextId');
        for (final e in entries) {
          (e! as Map).remove('id');
        }
      }
    }
    return json;
  }

  File write(final List<String> lines, {final String hour = '10'}) =>
      File('${journal.path}/Journal.2026-12-31T${hour}0000.01.log')
        ..writeAsStringSync(lines.map((l) => '$l\r\n').join());

  Future<void> compare(
    final List<String> lines,
    final Iterable<int> cuts,
  ) async {
    write(lines);
    await start();
    final expected = state();
    expect(read, hasLength(lines.length));
    await stop();
    for (final cut in cuts) {
      // Nothing of a run before may help.
      await openStore();
      write(lines.sublist(0, cut));
      await start();
      await checkpoints!.save();
      final before = state();
      await stop();

      await start();
      expect(read, isEmpty, reason: 'nothing new after $cut events');
      expect(state(), before, reason: 'the same after $cut events');
      await stop();

      write(lines);
      await start();
      expect(read, hasLength(lines.length - cut), reason: 'after $cut events');
      expect(state(), expected, reason: 'went on after $cut events');
      await stop();
    }
  }

  test('goes on at every event as if it had never stopped', () async {
    final lines = _log();
    await compare(lines, [for (var i = 1; i < lines.length; i++) i]);
  });

  test('keeps what Inara and EDAstro were not sent yet', () async {
    EdnaAppSettings()
      ..inaraApiKey = 'key'
      ..inaraSendData = true
      ..edastroSendData = true;
    await Future<void>.delayed(Duration.zero);
    final lines = [
      ..._log(),
      for (final type in ['Log', 'Sample', 'Analyse'])
        _line('ScanOrganic', {
          'ScanType': type,
          'Genus': r'$Codex_Ent_Bacterial_Genus_Name;',
          'Species': r'$Codex_Ent_Bacterial_01_Name;',
          'SystemAddress': 42,
          'Body': 1,
        }),
    ];
    void sentUntil(final DateTime at) => EdnaAppSettings()
      ..inaraSentUntil = at
      ..edastroSentUntil = at;
    int waiting(final String name, final String key) =>
        ((state()[name]! as Map)[key] as List).length;
    sentUntil(DateTime.utc(2026));
    await compare(lines, [for (var i = 1; i < lines.length; i++) i]);

    await start();
    expect(waiting('inara', 'pending'), greaterThan(0));
    // The docking, too.
    expect(waiting('edastro', 'queue'), 4);
    await checkpoints!.save();
    await stop();
    // Sent after the checkpoint was saved: not again.
    sentUntil(DateTime.utc(2027));
    await start();
    expect(read, isEmpty);
    expect(waiting('inara', 'pending'), 0);
    expect(waiting('edastro', 'queue'), 0);
  });

  group('each byte is read once', () {
    final newest = '/Journal.2026-12-31T100000.01.log';
    int log(final String hour) => File(
      '${journal.path}/Journal.2026-12-31T${hour}0000.01.log',
    ).lengthSync();
    Map<String, int> ofNewest(final int bytes) => {
      if (bytes > 0) '${journal.path}$newest': bytes,
    };
    (String, int) cursor() {
      final db = sqlite3.open(store.databaseFile.path);
      try {
        final row = db.select('SELECT file, offset FROM journal_read').single;
        return (row['file'] as String, row['offset'] as int);
      } finally {
        db.close();
      }
    }

    void append(final List<String> lines) =>
        File('${journal.path}$newest').writeAsStringSync(
          lines.map((l) => '$l\r\n').join(),
          mode: FileMode.append,
        );
    String jump(final int address) => _line('FSDJump', {
      'StarSystem': 'System $address',
      'SystemAddress': address,
      'StarPos': [1.0, 2.0, 3.0],
    });
    String music() => _line('Music', {'MusicTrack': 'Exploration'});
    List<Object?> visited() {
      final db = sqlite3.open(store.databaseFile.path);
      try {
        return [
          for (final row in db.select('SELECT system_address AS a FROM visit'))
            row['a'],
        ];
      } finally {
        db.close();
      }
    }

    test('at the first start', () async {
      write(_log(), hour: '09');
      write(_log());
      await start();
      expect(imported, log('09'));
      expect(followed, ofNewest(log('10')));
      expect(cursor(), (newest.substring(1), log('10')));
    });

    test('and nothing if there is nothing new', () async {
      // The last event is one which the import does not save.
      write([..._log(), music()]);
      await start();
      await quit();
      await start();
      expect([imported, followed], [0, isEmpty]);
      expect(read, isEmpty);
    });

    test('if something was appended, before or during the start', () async {
      write(_log());
      await start();
      await quit();
      final before = log('10');
      append([jump(5), music()]);
      await start(between: () => append([jump(6)]));
      expect([imported, followed], [0, ofNewest(log('10') - before)]);
      expect(read, ['FSDJump', 'Music', 'FSDJump']);
      expect(cursor(), (newest.substring(1), log('10')));
      expect(visited().where((a) => a == 5 || a == 6), unorderedEquals([5, 6]));
    });

    test('after a crash, from where the session is saved', () async {
      write(_log());
      await start();
      await quit();
      final saved = log('10');
      append([jump(5)]);
      await start();
      await recorder!.commit();
      expect(cursor().$2, log('10'));
      // Killed: the position of the import is ahead of the session's.
      await stop();
      await start();
      expect([imported, followed], [0, ofNewest(log('10') - saved)]);
      expect(visited().where((a) => a == 5), hasLength(1));

      // And the other way round: the import has the gap to read.
      await quit();
      final gap = log('10');
      append([music()]);
      await start();
      await checkpoints!.save();
      await stop(commit: false);
      expect(cursor().$2, gap);
      await start();
      expect([imported, followed], [log('10') - gap, isEmpty]);
    });

    test('a line which is completed during the start, and a newer log', () async {
      write(_log());
      await start();
      await quit();
      final before = log('10');
      final line = utf8.encode(
        '${_line('ReceiveText', {'From': 'Archer', 'Message': 'Grüße', 'Channel': 'wing'})}\r\n',
      );
      final cut = line.indexOf(0xc3) + 1;
      final file = File('${journal.path}$newest');
      void add(final List<int> bytes) =>
          file.writeAsBytesSync(bytes, mode: FileMode.append);
      add(line.sublist(0, cut));
      await start(
        between: () {
          add(line.sublist(cut));
          append([jump(5)]);
          write(_log().sublist(0, 4), hour: '11');
        },
      );
      for (var i = 0; i < 1000 && followed.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await recorder!.commit(all: true);
      expect(imported, 0);
      expect(followed, {
        '${journal.path}$newest': log('10') - before,
        '${journal.path}/Journal.2026-12-31T110000.01.log': log('11'),
      });
      expect(session.chat.map((m) => m.text), contains('Grüße'));
      expect(visited().where((a) => a == 5), hasLength(1));
      expect(cursor().$2, log('11'));
    });
  });

  group('what waits for EDSM', () {
    const allowed = {
      'edsm.sendData': true,
      'edsm.sendDataSince': '2026-01-01T00:00:00Z',
    };
    setUp(() async {
      mockPreferences(allowed);
      await EdnaAppSettings().initialize();
      EdnaAppSettings().edsmApiKey = 'key';
      addTearDown(() => EdnaAppSettings().edsmApiKey = null);
    });
    List<Object?> waiting() => EdsmJournalUpload.instance.queue;

    test('is saved before the position in the journal', () async {
      write(_log());
      await start();
      final expected = waiting();
      expect(expected, isNotEmpty);
      await checkpoints!.save();
      final saved = EdnaAppSettings().edsmJournalQueue;
      expect(saved, hasLength(expected.length));
      // Killed right then: nothing which is saved later counts.
      await stop();
      await EdnaAppSettings().saveEdsmJournalQueue(saved);
      await start();
      expect(read, isEmpty);
      expect(waiting(), expected);
    });

    test('is read again if it could not be saved', () async {
      debugPreferences = _LostPreferences(allowed);
      forgetPreferences();
      await EdnaAppSettings().initialize();
      final lines = _log();
      write(lines);
      await start();
      expect(waiting(), isNotEmpty);
      await checkpoints!.save();
      expect(store.readCheckpoint(), isEmpty);
    });
  });

  final real = Platform.environment['EDNA_TEST_JOURNAL'];
  test('goes on in a journal of the game', () async {
    final lines = File(real!).readAsStringSync().trimRight().split('\n');
    final step = (lines.length / 40).ceil();
    await compare(
      [for (final l in lines) l.trimRight()],
      [for (var i = 1; i < lines.length; i += step) i],
    );
  }, skip: real == null);

  test('what is appended to a journal which was read is followed', () async {
    final lines = _log();
    final file = write(lines);
    await start();
    await checkpoints!.save();
    await stop();
    await start();
    expect(session.isGameRunning, isTrue);
    expect(session.cmdr?.name, 'Jameson');
    file.writeAsStringSync(
      '${_line('Music', {'MusicTrack': 'GalaxyMap'})}\r\n',
      mode: FileMode.append,
      encoding: utf8,
    );
    for (var i = 0; i < 300 && read.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(read, ['Music']);
  });

  group('reads the newest log from its start', () {
    final lines = _log();
    Future<void> fromStart(
      final Future<void> Function() change, {
      final int? events,
    }) async {
      write(lines);
      await start();
      final expected = state();
      await checkpoints!.save();
      await stop();
      await change();
      await start();
      expect(read, hasLength(events ?? lines.length));
      if (events == null) expect(state(), expected);
    }

    Future<void> sql(final String statement) async {
      final db = sqlite3.open(store.databaseFile.path)..execute(statement);
      db.close();
    }

    test('without a checkpoint', () {
      return fromStart(() => sql('DELETE FROM session_checkpoint'));
    });
    test('with one of another version', () {
      return fromStart(
        () => sql(
          "UPDATE session_checkpoint SET state = replace(state, '\"edna\":\"', "
          "'\"edna\":\"0') WHERE name = 'position'",
        ),
      );
    });
    test('if a part is missing', () {
      return fromStart(
        () => sql("DELETE FROM session_checkpoint WHERE name = 'eddn'"),
      );
    });
    test('if a part cannot be used', () {
      // The last one: all the others have taken theirs.
      return fromStart(
        () => sql(
          "UPDATE session_checkpoint SET state = '{}' WHERE name = 'capi'",
        ),
      );
    });
    test('if a part says nothing', () {
      return fromStart(
        () => sql(
          'UPDATE session_checkpoint SET state = '
          "json_remove(state, '\$.part7') WHERE name = 'session'",
        ),
      );
    });
    test('if a part which has to says null', () {
      return fromStart(
        () => sql(
          'UPDATE session_checkpoint SET state = '
          "json_replace(state, '\$.part7', NULL) WHERE name = 'session'",
        ),
      );
    });
    for (final end in [0, -1]) {
      test('if it ends at $end', () {
        return fromStart(
          () => sql(
            'UPDATE session_checkpoint SET state = '
            "json_replace(state, '\$.end', $end) WHERE name = 'position'",
          ),
        );
      });
    }
    test('if it is another one of the same name and length', () async {
      final other = [...lines];
      other[6] = other[6].replaceFirst('o7', 'o9');
      await fromStart(() async => write(other), events: lines.length);
      expect(jsonEncode(state()), isNot(contains('o7')));
    });
    test('if it is shorter than it was', () {
      return fromStart(() async => write(lines.sublist(0, 5)), events: 5);
    });
    test('if there is a newer one', () {
      return fromStart(
        () async => write(lines.sublist(0, 3), hour: '11'),
        events: 3,
      );
    });
  });

  test('saves by itself a moment after an event', () async {
    write(_log());
    final checks = checkpoints = SessionCheckpoints(
      store: store,
      session: session,
      delay: const Duration(milliseconds: 20),
    );
    checks.follow(
      source = LocalPlayerJournalEventRecordSource(journal),
      consumers,
    );
    var saved = const <String, String>{};
    for (var i = 0; i < 300 && saved.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      saved = store.readCheckpoint();
    }
    expect(saved.keys, {
      'position',
      for (final c in consumers) c.checkpointName,
    });
  });
}
