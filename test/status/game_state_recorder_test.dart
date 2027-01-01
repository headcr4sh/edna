import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:edna/app_settings.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxyMap;
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/websocket_server.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/game_state_recorder.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock_preferences.dart';

class _DelayedStatus extends VisitedSystems {
  _DelayedStatus(File db) : super(file: () => db);

  final requested = Completer<void>();
  final response = Completer<Status?>();

  @override
  Future<Status?> lastStatus(String fid) async {
    if (fid != 'F1') return null;
    if (!requested.isCompleted) requested.complete();
    return response.future;
  }
}

class _Source extends PlayerJournalEventRecordSource {
  final events = StreamController<PlayerJournalEventRecord>();

  @override
  Stream<PlayerJournalEventRecord> stream() => events.stream;

  void add(final String event, [final Map<String, Object?> fields = const {}]) {
    events.add(
      PlayerJournalEventRecord.fromJson({
        'timestamp': '2026-12-31T10:00:00Z',
        'event': event,
        ...fields,
      }),
    );
  }
}

const _platinum = {'Type': 'Platinum'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late VisitedSystems store;
  late GameStateRecorder recorder;
  final session = SessionStorage();
  Status? status;
  Status? restored;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_game_state');
    store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    status = null;
    restored = null;
    GameWatch.processCheck = () async => null;
    recorder = GameStateRecorder(
      store: store,
      status: () => status,
      onStatus: (s) => restored = s,
    );
  });
  tearDown(() async {
    recorder.stop();
    session.clear();
    await store.close();
    dir.deleteSync(recursive: true);
  });

  /// Reads a journal as at the start of the app, up to its end.
  Future<_Source> play(final void Function(_Source) events) async {
    final source = _Source();
    recorder.start();
    session.listenTo(source);
    events(source);
    await pumpEventQueue();
    // A source which does not mark its end: known once it is quiet.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(session.isLoading, isFalse);
    return source;
  }

  void login(final _Source s, [final String fid = 'F1']) => s
    ..add('Commander', {'FID': fid, 'Name': 'Jameson'})
    ..add('LoadGame', {'FID': fid, 'Commander': 'Jameson', 'Credits': 10});

  test('saves the status, but not the one of the main menu', () async {
    Status at(final int second, final Map<String, Object?> fields) =>
        Status.fromJson({
          'timestamp': '2026-12-31T10:00:0${second}Z',
          'event': 'Status',
          ...fields,
        });
    status = at(1, {
      'Flags': 16777240,
      'Fuel': {'FuelMain': 8.0},
    });
    await play(login);
    await recorder.save();
    var saved = (await store.lastStatus('F1'))!;
    expect(saved.timestamp, DateTime.utc(2026, 12, 31, 10, 0, 1));
    expect(saved.fuelMain, 8);

    // Written again, saying the same.
    status = at(2, {
      'Flags': 16777240,
      'Fuel': {'FuelMain': 8.0},
    });
    await recorder.save();
    status = at(3, {'Flags': 0});
    await recorder.save();
    saved = (await store.lastStatus('F1'))!;
    expect(saved.timestamp.second, 1, reason: 'not written again');
    expect(saved.flags, 16777240);
  });

  test('the status of one commander is not saved for the next', () async {
    Status at(final int second, final double fuel) => Status.fromJson({
      'timestamp': '2026-12-31T10:00:${'$second'.padLeft(2, '0')}Z',
      'event': 'Status',
      'Flags': 16777240,
      'Fuel': {'FuelMain': fuel},
    });
    Future<double?> fuel(final String fid) async =>
        (await store.lastStatus(fid))?.fuelMain;
    await store.saveStatus('F2', at(0, 3));
    status = at(1, 8);
    final source = await play(login);
    await recorder.save();
    // Not saved before the other one came.
    status = at(5, 7);
    for (final event in ['Commander', 'LoadGame']) {
      source.add(event, {
        'timestamp': '2026-12-31T10:00:10Z',
        'FID': 'F2',
        'Name': 'Other',
        'Commander': 'Other',
      });
    }
    await pumpEventQueue();
    expect(session.journalState?.fid, 'F2');
    await recorder.save();
    expect((await fuel('F1'), await fuel('F2')), (8, 3));
    status = at(11, 2);
    await recorder.save();
    expect((await fuel('F1'), await fuel('F2')), (8, 2));
    // Within the same second: it is known whose it was.
    login(source);
    await pumpEventQueue();
    await recorder.save();
    expect((await fuel('F1'), await fuel('F2')), (8, 2));
  });

  test('every field of the status comes back', () async {
    const json = {
      'Flags': 3,
      'Flags2': 4,
      'GuiFocus': 5,
      'Pips': [2, 8, 0],
      'FireGroup': 1,
      'Fuel': {'FuelMain': 8.5, 'FuelReservoir': 0.25},
      'Cargo': 12.0,
      'LegalState': 'Clean',
      'Balance': 99000000000,
      'Destination': {'System': 10477373803, 'Body': 3, 'Name': 'Earth'},
      'Latitude': 1.5,
      'Longitude': -2.5,
      'Altitude': 300.0,
      'Heading': 90.0,
      'BodyName': 'Earth',
      'PlanetRadius': 6371000.0,
      'Oxygen': 1.0,
      'Health': 0.5,
      'Temperature': 290.0,
      'SelectedWeapon': r'$humanoid_fists_name;',
      'Gravity': 1.0,
    };
    // A field the game adds needs a column, too.
    expect(json.keys, containsAll(Status.extraKeys));
    await store.saveStatus('F1', Status.fromJson({...json}));
    expect((await store.lastStatus('F1'))!.toJson(), json);
    expect(await store.lastStatus('F2'), isNull);
  });

  String line(
    final String event, [
    final Map<String, Object?> fields = const {},
  ]) =>
      '${jsonEncode({'timestamp': '2026-12-31T10:00:00Z', 'event': event, ...fields})}\n';
  String commander(final String fid) =>
      line('Commander', {'FID': fid, 'Name': 'Jameson'}) +
      line('LoadGame', {'FID': fid, 'Commander': 'Jameson', 'Credits': 10});
  String location(final String name, final int address) => line('Location', {
    'StarSystem': name,
    'SystemAddress': address,
    'StarPos': [1.0, 2.0, 3.0],
  });
  final refined = line('MiningRefined', _platinum);
  final menu =
      line('Fileheader', {'part': 1}) +
      line('Music', {'MusicTrack': 'MainMenu'});

  File log(final int hour, [final int part = 1]) =>
      File('${dir.path}/Journal.2026-12-31T${hour}0000.0$part.log');

  /// Follows the journal files as the app does.
  Future<LocalPlayerJournalEventRecordSource> follow() async {
    final source = LocalPlayerJournalEventRecordSource(
      dir,
      retryInterval: const Duration(milliseconds: 20),
      pollInterval: const Duration(milliseconds: 10),
      readCompanionFiles: false,
    );
    recorder.start();
    session.listenTo(source);
    return source;
  }

  Future<void> until(final bool Function() done) async {
    for (var i = 0; i < 250 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
  }

  test(
    'shutdown in the latest journal restores the retained telemetry',
    () async {
      log(10).writeAsStringSync(commander('F1') + line('Shutdown'));
      await store.saveStatus('F1', Status.fromJson({'Flags': 0x04000000}));
      await follow();
      await until(() => !session.isLoading && restored != null);
      expect(session.isGameRunning, isFalse);
      expect(session.hasCommander, isTrue);
      expect(session.hasActiveCommander, isFalse);
      expect(restored?.flags, 0x04000000);
    },
  );

  test('a late status read cannot cross a commander change', () async {
    final slow = _DelayedStatus(File('${dir.path}/galaxy.db'));
    store = slow;
    recorder = GameStateRecorder(
      store: slow,
      onStatus: (value) => restored = value,
    );
    final file = log(10)
      ..writeAsStringSync(
        commander('F1') + line('Music', {'MusicTrack': 'MainMenu'}),
      );
    await follow();
    await until(() => slow.requested.isCompleted);
    file.writeAsStringSync(
      commander('F2') + line('Music', {'MusicTrack': 'MainMenu'}),
      mode: FileMode.append,
    );
    await until(() => session.cmdr?.fid == 'F2' && !session.hasActiveCommander);
    slow.response.complete(Status.fromJson({'Flags': 1}));
    await pumpEventQueue();
    expect(restored, isNull);
  });

  test('only a playing commander receives mission expiry warnings', () async {
    final mission = line('MissionAccepted', {
      'Name': 'Mission_Courier',
      'MissionID': 2,
      'Expiry': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 40))
          .toIso8601String(),
    });
    log(10).writeAsStringSync(commander('F1') + mission + line('Shutdown'));
    await follow();
    await until(() => !session.isLoading);
    expect(session.missions, hasLength(1));
    Iterable<Object> warnings() =>
        session.feed.where((e) => e.kind == 'missionExpiring');
    expect(warnings(), isEmpty);
    final next = log(11)..writeAsStringSync(menu);
    await until(() => session.isGameRunning);
    session.feedPart.checkMissions();
    expect(warnings(), isEmpty);
    next.writeAsStringSync(commander('F1'), mode: FileMode.append);
    await until(() => session.hasActiveCommander);
    session.feedPart.checkMissions();
    expect(warnings(), hasLength(1));
  });

  test(
    'clients keep offline telemetry in the menu and lose it on a switch',
    () async {
      mockPreferences();
      final settings = EdnaAppSettings();
      await settings.initialize();
      final journal = PlayerJournal();
      settings.journalDirOverride = dir.path;
      addTearDown(() {
        settings.journalDirOverride = null;
        journal.refreshLocation();
      });
      File('${dir.path}/Status.json').writeAsStringSync(
        jsonEncode({
          'event': 'Status',
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'Flags': 0,
        }),
      );
      journal.refreshLocation();
      recorder = GameStateRecorder(store: store);
      await store.saveStatus(
        'F1',
        Status.fromJson({
          'Flags': 0x04000000,
          'Fuel': {'FuelMain': 8},
        }),
      );
      log(10).writeAsStringSync(commander('F1') + line('Shutdown'));
      final file = log(11)..writeAsStringSync(menu);
      await follow();
      await until(
        () =>
            !session.isLoading &&
            journal.lastKnownStatus.isKnown &&
            journal.status.online,
      );
      final server = WebsocketServer();
      final state = server.currentGameState();
      expect(state.running, isTrue);
      expect(state.status.fuelMain, 8);
      expect(state.status.online, isFalse);
      file.writeAsStringSync(commander('F2'), mode: FileMode.append);
      await until(() => session.cmdr?.fid == 'F2');
      expect(journal.lastKnownStatus.isKnown, isFalse);
      expect(server.currentGameState().status.isKnown, isFalse);
      expect(await store.lastStatus('F2'), isNull);
    },
  );

  test('a game left in its main menu shows its last session, until a commander '
      'is in it', () async {
    await store.saveStatus(
      'F1',
      Status.fromServer(
        online: true,
        flags: 0x04000000,
        flags2: 0,
        guiFocus: 0,
      ),
    );
    log(10).writeAsStringSync(
      line('Fileheader', {'part': 1}) +
          commander('F2') +
          location('Diso', 4) +
          commander('F1') +
          location('Lave', 6) +
          refined,
    );
    // It went on in another file, from where the captain's ship was no news.
    log(10, 2).writeAsStringSync(
      line('Fileheader', {'part': 2}) +
          location('Leesti', 5) +
          line('JoinACrew', {'Captain': 'Other', 'Telepresence': true}) +
          location('Sol', 7) +
          line('QuitACrew', {'Captain': 'Other'}) +
          line('Shutdown'),
    );
    // Since then the game was only looked at.
    log(11).writeAsStringSync(menu + line('Shutdown'));
    final file = log(12)..writeAsStringSync(menu);
    final feed = session.feed.length;
    await follow();
    await until(() => session.place != null && restored != null);
    expect(session.asOf, DateTime.utc(2026, 12, 31, 10));
    expect(session.commanderName, 'Jameson');
    expect(session.cmdr?.fid, 'F1');
    expect(session.mining.totalRefined, 1);
    expect(session.currentGalaxySystem?.name, 'Leesti');
    expect(session.tracker.systemName, 'Leesti');
    expect(restored?.flags, 0x04000000);
    // Nobody but the pages hears of it.
    expect(session.jumpLog.current, isNull);
    expect(session.hasActiveCommander, isFalse);
    expect(session.feed, hasLength(feed));

    // Another commander: nothing of the first one stays.
    file.writeAsStringSync(commander('F2'), mode: FileMode.append);
    await until(() => session.cmdr?.fid == 'F2');
    expect(session.asOf, isNull);
    expect(session.mining.isEmpty, isTrue);
    expect(session.currentGalaxySystem, isNull);
    expect(session.tracker.systemName, isNull);
    expect(session.place?.system, 'Diso', reason: 'their own last place');
  });

  test('another commander is not where the one before was', () async {
    final file = log(10)
      ..writeAsStringSync(
        commander('F2') +
            location('Diso', 4) +
            commander('F1') +
            location('Lave', 6),
      );
    await follow();
    await until(() => !session.isLoading);
    session.setGalaxyMap(GalaxyMap(current: session.currentGalaxySystem!));
    expect(session.currentGalaxySystem?.name, 'Lave');

    file.writeAsStringSync(commander('F2'), mode: FileMode.append);
    await until(() => session.cmdr?.fid == 'F2');
    expect(session.place?.system, 'Diso');
    expect(session.currentGalaxySystem, isNull);
    expect(session.galaxyMap, isNull);
    expect(session.location, isNull);

    file.writeAsStringSync(location('Leesti', 5), mode: FileMode.append);
    await until(() => session.place?.system == 'Leesti');
    expect(session.currentGalaxySystem?.name, 'Leesti');
  });

  test('a journal which tells of a commander is shown as it is', () async {
    log(10).writeAsStringSync(commander('F1') + refined);
    final file = log(11)..writeAsStringSync(commander('F1'));
    await follow();
    await until(() => !session.isLoading);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(session.mining.isEmpty, isTrue);
    expect(session.asOf, isNull);
    file.writeAsStringSync(line('Shutdown'), mode: FileMode.append);
    await until(() => !session.isGameRunning);
    expect(session.asOf, DateTime.utc(2026, 12, 31, 10));
  });

  test('no session before, nothing shown', () async {
    log(10).writeAsStringSync(menu);
    await follow();
    await until(() => !session.isLoading);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(restored, isNull);
  });
}
