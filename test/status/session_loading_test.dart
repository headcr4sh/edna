import 'dart:async';

import 'package:edna/player_journal/player_journal.dart';
import 'package:fake_async/fake_async.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Source extends PlayerJournalEventRecordSource {
  final controller = StreamController<PlayerJournalEventRecord>.broadcast();

  @override
  Stream<PlayerJournalEventRecord> stream() => controller.stream;
}

PlayerJournalEventRecord _event(
  final String event, [
  Map<String, dynamic> fields = const {},
]) => PlayerJournalEventRecord.fromJson({
  'timestamp': '2026-12-08T12:00:00Z',
  'event': event,
  if (event == 'Commander') ...{'FID': 'F1', 'Name': 'Jameson'},
  ...fields,
});

void main() {
  // The first page shown depends on these: a status page shown before the
  // replay is over showed a game which had ended long ago.
  test('loading lasts until the replay settles, not its first event', () {
    fakeAsync((async) {
      final session = SessionStorage();
      final source = _Source();
      session.listenTo(source);
      expect(session.isLoading, isTrue);
      source.controller.add(_event('Commander'));
      async.flushMicrotasks();
      expect(session.isLoading, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(session.isLoading, isFalse);
      expect(session.isGameRunning, isTrue);
      session.clear();
    });
  });

  test('a replay marked at its end is known at once, told only then', () {
    fakeAsync((async) {
      final session = SessionStorage();
      final source = _Source();
      session.listenTo(source);
      // What the start loads besides the journal (bookmarks, ...) is in.
      async.flushMicrotasks();
      final told = <bool>[];
      session.addListener(() => told.add(session.isLoading));
      source.controller
        ..add(_event('Commander'))
        ..add(_event('Music')..endsReplay = true);
      async.flushMicrotasks();
      expect(session.isLoading, isFalse);
      expect(session.cmdr?.name, 'Jameson');
      // Not for each event of the replay: only once it is over.
      expect(told, isNotEmpty);
      expect(told, everyElement(isFalse));
      session.clear();
    });
  });

  test(
    'a new save under the same FID clears the session without a database',
    () {
      fakeAsync((async) {
        final session = SessionStorage();
        final source = _Source();
        session.listenTo(source);
        source.controller
          ..add(_event('Commander'))
          ..add(
            _event('LoadGame', {
              'FID': 'F1',
              'Commander': 'Jameson',
              'Credits': 200,
            })..endsReplay = true,
          );
        async.flushMicrotasks();
        final previous = session.player;
        expect(session.cmdr?.name, 'Jameson');
        source.controller.add(
          _event('NewCommander', {
            'FID': 'F1',
            'Name': 'Fresh',
            'Package': 'starter',
          }),
        );
        async.flushMicrotasks();
        expect(session.player, isNot(same(previous)));
        expect(session.cmdr?.name, 'Fresh');
        expect(session.loadGame, isNull);
        source.controller.add(_event('ClearSavedGame', {'FID': 'F1'}));
        async.flushMicrotasks();
        expect(session.cmdr, isNull);
        session.clear();
      });
    },
  );

  test('a replay ending in Shutdown is not a running game', () {
    fakeAsync((async) {
      final session = SessionStorage();
      final source = _Source();
      session.listenTo(source);
      source.controller
        ..add(_event('Commander'))
        ..add(_event('Shutdown'));
      async.flushMicrotasks();
      expect(session.isLoading, isFalse);
      expect(session.isGameRunning, isFalse);
      session.clear();
    });
  });

  test('only external commodity payments count during replay and live', () {
    fakeAsync((async) {
      final session = SessionStorage();
      final source = _Source();
      session.listenTo(source);

      PlayerJournalEventRecord buy(final int market) => _event('MarketBuy', {
        'MarketID': market,
        'Type': 'titanium',
        'Count': 10,
        'TotalCost': 40000,
      });
      PlayerJournalEventRecord sell(final int market) => _event('MarketSell', {
        'MarketID': market,
        'Type': 'titanium',
        'Count': 10,
        'TotalSale': 50000,
        'AvgPricePaid': 4000,
      });

      source.controller
        ..add(_event('Commander'))
        ..add(
          _event('CarrierLocation', {
            'CarrierType': 'FleetCarrier',
            'CarrierID': 7,
            'StarSystem': 'Sol',
          }),
        )
        ..add(
          _event('CarrierLocation', {
            'CarrierType': 'SquadronCarrier',
            'CarrierID': 8,
            'StarSystem': 'Sol',
          }),
        )
        ..add(buy(7))
        ..add(sell(7))
        ..add(buy(8)..endsReplay = true);
      async.flushMicrotasks();
      expect(session.earnings.costs, 40000);
      expect(session.earnings.income, 0);
      expect(session.earnings.recent.single.amount, 40000);

      source.controller
        ..add(sell(7))
        ..add(sell(9));
      async.flushMicrotasks();
      expect(session.earnings.costs, 40000);
      expect(session.earnings.income, 50000);
      expect(session.earnings.recent.map((payment) => payment.amount), [
        50000,
        40000,
      ]);
      session.clear();
      source.controller.close();
    });
  });

  test('the current music track is restored by replay and updated live', () {
    fakeAsync((async) {
      final session = SessionStorage();
      final source = _Source();
      final tracks = <String?>[];
      void recordTrack() => tracks.add(session.musicTrack);

      session.listenTo(source);
      // What the start loads besides the journal (bookmarks, ...) is in.
      async.flushMicrotasks();
      session.addListener(recordTrack);
      source.controller.add(
        _event('Music', {'MusicTrack': 'FleetCarrier_Managment'})
          ..endsReplay = true,
      );
      async.flushMicrotasks();
      expect(session.musicTrack, 'FleetCarrier_Managment');

      for (final track in [
        'DockingComputer',
        'FleetCarrier_Managment',
        'NoTrack',
      ]) {
        source.controller.add(_event('Music', {'MusicTrack': track}));
        async.flushMicrotasks();
        expect(session.musicTrack, track);
      }
      expect(tracks, [
        'FleetCarrier_Managment',
        'DockingComputer',
        'FleetCarrier_Managment',
        'NoTrack',
      ]);

      source.controller
        ..add(_event('Music', {'MusicTrack': 'FleetCarrier_Managment'}))
        ..add(_event('Shutdown'));
      async.flushMicrotasks();
      expect(session.musicTrack, isNull);
      session.removeListener(recordTrack);
      session.clear();
      source.controller.close();
    });
  });

  test(
    'remote travel at the replay boundary and live leaves the pilot in place',
    () {
      fakeAsync((async) {
        final session = SessionStorage();
        final source = _Source();
        final raw = <String>[];
        final forwarded = <String>[];
        source.stream().listen((event) => raw.add(event.event));
        source.commanderEvents().listen((event) => forwarded.add(event.event));
        session.listenTo(source);
        const home = {
          'StarSystem': 'Sol',
          'SystemAddress': 1,
          'StarPos': [0, 0, 0],
        };
        const away = {
          'StarSystem': 'Lave',
          'SystemAddress': 2,
          'StarPos': [75, 0, 0],
          'Multicrew': true,
        };
        source.controller
          ..add(_event('Commander'))
          ..add(_event('Location', home))
          ..add(_event('JoinACrew', {'Telepresence': true}))
          ..add(_event('Location', away)..endsReplay = true);
        async.flushMicrotasks();
        expect(session.isLoading, isFalse);
        expect(session.currentGalaxySystem?.name, 'Sol');
        final changes = session.jumpLogChanges.value;
        source.controller
          ..add(
            _event('ChangeCrewRole', {'Role': 'Idle', 'Telepresence': true}),
          )
          ..add(_event('StartJump', {...away, 'JumpType': 'Hyperspace'}));
        async.flushMicrotasks();
        expect(session.hyperspaceJump, isNull);
        source.controller
          ..add(_event('SupercruiseEntry', away))
          ..add(_event('FSDJump', away))
          ..add(_event('CarrierJump', away))
          ..add(_event('FSSDiscoveryScan', {'BodyCount': 42}))
          ..add(_event('Docked', {...away, 'StationName': 'Lave Station'}));
        async.flushMicrotasks();
        expect(session.hyperspaceJump, isNull);
        expect(session.location?.starsystem, 'Sol');
        expect(session.currentGalaxySystem?.name, 'Sol');
        expect(session.tracker.systemName, 'Sol');
        expect(session.tracker.bodyCount, isNull);
        expect(session.docked, isNull);
        expect(session.jumpLogChanges.value, changes);
        expect(raw, contains('FSDJump'));
        expect(forwarded, [
          'Commander',
          'Location',
          'JoinACrew',
          'ChangeCrewRole',
        ]);
        source.controller
          ..add(_event('QuitACrew'))
          ..add(_event('Location', home))
          ..add(_event('JoinACrew', {'Telepresence': false}))
          ..add(_event('FSDJump', away));
        async.flushMicrotasks();
        expect(session.currentGalaxySystem?.name, 'Lave');
        expect(session.jumpLog.jumps, hasLength(2));
        expect(forwarded.last, 'FSDJump');
        session.clear();
        source.controller.close();
      });
    },
  );

  test('no journal at all: no game', () {
    fakeAsync((async) {
      final session = SessionStorage();
      session.listenTo(_Source());
      async.elapse(const Duration(seconds: 3));
      expect(session.isLoading, isFalse);
      expect(session.isGameRunning, isFalse);
      session.clear();
    });
  });
}
