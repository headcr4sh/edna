import 'dart:async';
import 'dart:io';

import 'package:edna/cargo/cargo_model.dart' show CargoHold;
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/player_journal/event_record/player_journal_event_record.dart';
import 'package:edna/player_journal/player_journal_event_record_source.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/game_state_recorder.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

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

const _gold = {
  'Vessel': 'Ship',
  'Count': 5,
  'Inventory': [
    {'Name': 'gold', 'Count': 5, 'Stolen': 0},
  ],
};
const _emptyMissions = {
  'Active': <Object?>[],
  'Failed': <Object?>[],
  'Complete': <Object?>[],
};
const _mission = {'MissionID': 7, 'Name': 'Mission_Courier'};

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
    SessionStorage.gameProcessCheck = () async => null;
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

  test('saves what the journal says, once per change, as JSONB', () async {
    final source = await play((s) {
      login(s);
      s
        ..add('Missions', _emptyMissions)
        ..add('MissionAccepted', _mission);
    });
    await recorder.save();
    var saved = await store.gameState('F1');
    expect(saved['missions']!.json, [containsPair('id', 7)]);
    expect(saved['missions']!.at, DateTime.utc(2026, 12, 31, 10));
    expect(saved['cmdr']!.json, containsPair('fid', 'F1'));
    expect(saved['journal/Commander']!.json, containsPair('Name', 'Jameson'));
    expect(saved.keys, isNot(contains('ship')), reason: 'no Loadout');

    // The same again is no change.
    source.add('Missions', {
      ..._emptyMissions,
      'Active': [_mission],
    });
    await pumpEventQueue();
    await recorder.save();
    expect((await store.gameState('F1'))['missions']!.revision, 1);
    source.add('MissionAbandoned', _mission);
    await pumpEventQueue();
    await recorder.save();
    saved = await store.gameState('F1');
    expect(saved['missions']!.revision, 2);
    expect(saved['missions']!.json, isEmpty);

    if (sqlite3.version.versionNumber >= 3045000) {
      await store.close();
      final raw = sqlite3.open('${dir.path}/galaxy.db');
      expect(
        raw.select('SELECT DISTINCT typeof(json) AS t FROM game_state').rows,
        [
          ['blob'],
        ],
      );
      raw.close();
    }
  });

  test('a journal which does not mention it keeps what was saved, one which '
      'says there is none does not', () async {
    await play((s) {
      login(s);
      s
        ..add('Missions', _emptyMissions)
        ..add('MissionAccepted', _mission);
    });
    await recorder.save();

    await play(login);
    await recorder.save();
    expect((await store.gameState('F1'))['missions']!.json, hasLength(1));

    // Added since, but not all there is.
    await play((s) {
      login(s);
      s.add('MissionAccepted', {..._mission, 'MissionID': 8});
    });
    await recorder.save();
    expect((await store.gameState('F1'))['missions']!.json, [
      containsPair('id', 7),
    ]);

    await play((s) {
      login(s);
      s.add('Missions', _emptyMissions);
    });
    await recorder.save();
    expect((await store.gameState('F1'))['missions']!.json, isEmpty);
  });

  test('does not save the state of one commander for another', () async {
    final source = await play((s) {
      login(s);
      s
        ..add('Cargo', _gold)
        ..add('Missions', _emptyMissions)
        ..add('MissionAccepted', _mission);
    });
    await recorder.save();
    login(source, 'F2');
    await pumpEventQueue();
    await recorder.save();
    final other = await store.gameState('F2');
    expect(other['cmdr']!.json, containsPair('fid', 'F2'));
    expect(other['journal/Commander']!.json, containsPair('FID', 'F2'));
    expect(other.keys, isNot(contains('missions')));
    expect((await store.gameState('F1'))['missions']!.json, hasLength(1));
  });

  test('nor if both are in the journal read at the start', () async {
    await play((s) {
      login(s);
      s
        ..add('Missions', _emptyMissions)
        ..add('MissionAccepted', _mission);
      login(s, 'F2');
    });
    await recorder.save();
    final saved = await store.gameState('F2');
    expect(saved['cmdr']!.json, containsPair('fid', 'F2'));
    expect(saved.keys, isNot(contains('missions')));
  });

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
    var saved = (await store.gameState('F1'))['status']!;
    expect(saved.at, DateTime.utc(2026, 12, 31, 10, 0, 1));
    expect(Status.fromJson((saved.json! as Map).cast()).fuelMain, 8);

    // Written again, saying the same.
    status = at(2, {
      'Flags': 16777240,
      'Fuel': {'FuelMain': 8.0},
    });
    await recorder.save();
    status = at(3, {'Flags': 0});
    await recorder.save();
    saved = (await store.gameState('F1'))['status']!;
    expect(saved.revision, 1);
    expect(saved.json, containsPair('Flags', 16777240));
  });

  const location = {
    'StarSystem': 'Leesti',
    'SystemAddress': 5,
    'StarPos': [1.0, 2.0, 3.0],
  };

  /// A session of the game, saved, and E.D.N.A. closed after it.
  Future<void> playedBefore() async {
    status = Status.fromServer(
      online: true,
      flags: 0x04000000,
      flags2: 0,
      guiFocus: 0,
    );
    await play((s) {
      login(s);
      s
        ..add('Location', location)
        ..add('Missions', _emptyMissions)
        ..add('MissionAccepted', _mission)
        ..add('MiningRefined', {'Type': 'Platinum'});
    });
    session.setCargo(
      CargoHold.tryFromJson({
        'items': [
          {'symbol': 'gold', 'name': 'Gold', 'count': 5},
        ],
      }),
    );
    session.reported.onEvent('Cargo');
    await recorder.save();
    recorder.stop();
    session.clear();
    status = null;
    expect(session.cmdr, isNull);
  }

  Future<void> untilRestored() async {
    for (var i = 0; i < 50 && !session.isRestored; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  test('a game left in its main menu shows the last state, until a commander '
      'is in it', () async {
    await playedBefore();
    final feed = session.feed.length;
    final source = await play(
      (s) => s.add('Music', {'MusicTrack': 'MainMenu'}),
    );
    await untilRestored();
    expect(session.isRestored, isTrue);
    expect(session.asOf, DateTime.utc(2026, 12, 31, 10));
    expect(session.cmdr?.fid, 'F1');
    expect(session.commander?.name, 'Jameson');
    expect(session.missions.single.id, 7);
    expect(session.mining.totalRefined, 1);
    expect(session.currentGalaxySystem?.name, 'Leesti');
    expect(session.tracker.systemName, 'Leesti');
    expect(restored?.flags, 0x04000000);
    expect(restored?.online, isFalse);
    // Nobody but the pages hears of it.
    expect(session.jumpLog.current, isNull);
    expect(session.missionTracker.missions, isEmpty);
    expect(session.hasActiveCommander, isFalse);
    expect(session.feed, hasLength(feed));
    expect(session.reported.changes, isEmpty);
    // Nor does a service with an empty hold take it away.
    final hold = session.cargo;
    expect(hold, isNotNull);
    session.setCargo(null);
    expect(session.cargo, same(hold));

    // Another commander: nothing of the first one stays, or is saved as theirs.
    login(source, 'F2');
    await pumpEventQueue();
    expect(session.isRestored, isFalse);
    expect(session.asOf, isNull);
    expect(session.cmdr?.fid, 'F2');
    expect(session.missions, isEmpty);
    expect(session.mining.isEmpty, isTrue);
    expect(session.cargo, isNull);
    expect(session.currentGalaxySystem, isNull);
    await recorder.save();
    expect(await store.gameState('F2'), isNot(contains('missions')));
    expect(await store.gameState('F2'), isNot(contains('mining')));
    expect((await store.gameState('F1'))['missions']!.json, hasLength(1));
  });

  test('a journal which tells of a commander is shown as it is', () async {
    await playedBefore();
    final source = await play(login);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(session.isRestored, isFalse);
    expect(session.missions, isEmpty);
    expect(session.asOf, isNull);
    source.add('Shutdown');
    await pumpEventQueue();
    expect(session.asOf, DateTime.utc(2026, 12, 31, 10));
  });

  test('nothing saved yet, nothing shown', () async {
    await play((s) => s.add('Music', {'MusicTrack': 'MainMenu'}));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(session.isRestored, isFalse);
    expect(restored, isNull);
  });
}
