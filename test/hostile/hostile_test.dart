import 'dart:io';

import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/hostile/commander_db.dart';
import 'package:edna/hostile/hostile_alert.dart';
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/hostile/hostile_tracker.dart';
import 'package:edna/network/protocol.dart' show HostileRequestMessage;
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _t0 = DateTime.utc(2026, 5, 1, 12);

Map<String, dynamic> ev(
  final String event,
  final Duration after, [
  final Map<String, dynamic> fields = const {},
]) => {
  'timestamp': _t0.add(after).toIso8601String(),
  'event': event,
  ...fields,
};

Map<String, dynamic> died(final Duration after, final String killer) =>
    ev('Died', after, {
      'KillerName': 'Cmdr $killer',
      'KillerShip': 'fer_de_lance',
      'KillerRank': 'Elite',
    });

Map<String, dynamic> crime(final Duration after, final String offender) => ev(
  'CrimeVictim',
  after,
  {'Offender': offender, 'CrimeType': 'murder', 'Bounty': 2000000},
);

Map<String, dynamic> interdicted(final Duration after, final String by) => ev(
  'Interdicted',
  after,
  {'Submitted': false, 'Interdictor': by, 'IsPlayer': true, 'CombatRank': 8},
);

Map<String, dynamic> targeted(final Duration after, final String name) =>
    ev('ShipTargeted', after, {
      'TargetLocked': true,
      'Ship': 'anaconda',
      'ScanStage': 1,
      'PilotName': '\$cmdr_decorated:#name=$name;',
      'PilotName_Localised': 'CMDR $name',
      'PilotRank': 'Deadly',
    });

HostileTracker _tracker(final Iterable<Map<String, dynamic>> events) {
  final t = HostileTracker();
  t.apply(ev('Location', Duration.zero, {'StarSystem': 'Shinrarta Dezhra'}));
  for (final e in events) {
    t.apply(e);
  }
  return t;
}

void main() {
  group('rules', () {
    test('a single stray shot or a lawful kill does not count', () {
      expect(_tracker([crime(Duration.zero, 'Jameson')]).report.hostiles, []);
      // Killed while wanted: no crime of theirs.
      expect(
        _tracker([died(const Duration(minutes: 1), 'Jameson')]).report.hostiles,
        [],
      );
    });

    test('a kill the game recorded as a crime counts', () {
      final h = _tracker([
        crime(const Duration(minutes: 1), 'Jameson'),
        died(const Duration(minutes: 1), 'Jameson'),
      ]).report.hostiles.single;
      expect(h.name, 'Jameson');
      expect(h.reason, HostileReason.killedUnlawfully);
      expect(h.ship, 'fer_de_lance');
      expect(h.lastSystem, 'Shinrarta Dezhra');
    });

    test('an interdiction and a kill after it count', () {
      final h = _tracker([
        interdicted(const Duration(minutes: 1), 'Jameson'),
        died(const Duration(minutes: 4), 'Jameson'),
      ]).report.hostiles.single;
      expect(h.reason, HostileReason.interdictedAndKilled);
    });

    test('repeated attacks count, if on separate occasions', () {
      expect(
        _tracker([
          crime(const Duration(minutes: 1), 'Jameson'),
          crime(const Duration(minutes: 2), 'Jameson'),
        ]).report.hostiles,
        [],
      );
      expect(
        _tracker([
          crime(const Duration(minutes: 1), 'Jameson'),
          crime(const Duration(hours: 2), 'Jameson'),
        ]).report.hostiles.single.reason,
        HostileReason.repeatedAttacks,
      );
    });

    test('self-defence and the own wing do not count', () {
      expect(
        _tracker([
          ev('PVPKill', Duration.zero, {'Victim': 'Jameson', 'CombatRank': 5}),
          crime(const Duration(minutes: 1), 'Jameson'),
          died(const Duration(minutes: 1), 'Jameson'),
        ]).report.hostiles,
        [],
      );
      expect(
        _tracker([
          ev('WingJoin', Duration.zero, {
            'Others': ['Jameson'],
          }),
          crime(const Duration(minutes: 1), 'Jameson'),
          died(const Duration(minutes: 1), 'Jameson'),
        ]).report.hostiles,
        [],
      );
    });

    test('NPC killers are not commanders', () {
      expect(
        _tracker([
          crime(const Duration(minutes: 1), 'Jameson'),
          ev('Died', const Duration(minutes: 1), {
            'KillerName': r'$ShipName_Police_Federation;',
          }),
          ev('Died', const Duration(hours: 3), {'KillerName': 'Rico Gomez'}),
        ]).report.hostiles,
        [],
      );
    });

    test('clearing forgets what happened until then', () {
      final t = _tracker([
        crime(const Duration(minutes: 1), 'Jameson'),
        died(const Duration(minutes: 1), 'Jameson'),
      ]);
      expect(t.clear('jameson', _t0.add(const Duration(hours: 1))), isTrue);
      expect(t.report.hostiles, []);
      // Attacked again: listed again.
      t.apply(interdicted(const Duration(hours: 2), 'Jameson'));
      t.apply(died(const Duration(hours: 2, minutes: 2), 'Jameson'));
      expect(
        t.report.hostiles.single.reason,
        HostileReason.interdictedAndKilled,
      );
    });
  });

  group('in range', () {
    test('noticed lately in the current system', () {
      final t = _tracker([
        crime(const Duration(minutes: 1), 'Jameson'),
        died(const Duration(minutes: 1), 'Jameson'),
        targeted(const Duration(hours: 5), 'Jameson'),
      ]);
      final seen = _t0.add(const Duration(hours: 5));
      expect(t.report.inRange(seen.add(const Duration(minutes: 9))), [
        t.report.hostiles.single,
      ]);
      expect(t.report.inRange(seen.add(const Duration(minutes: 11))), []);
      // A jump leaves them behind.
      t.apply(
        ev('FSDJump', const Duration(hours: 5, minutes: 1), {
          'StarSystem': 'Sol',
        }),
      );
      expect(t.report.inRange(seen), []);
    });

    test('the commanders around are forgotten on leaving', () {
      List<String> around(final HostileTracker t) => [
        for (final n in t.report.nearby) n.name,
      ];
      final t = _tracker([targeted(const Duration(minutes: 1), 'Jameson')]);
      expect(around(t), ['Jameson']);
      // Docking or a Location in the same system: still here.
      t.apply(
        ev('Location', const Duration(minutes: 2), {
          'StarSystem': 'Shinrarta Dezhra',
        }),
      );
      expect(around(t), ['Jameson']);
      // A jump to another system.
      t.apply(ev('FSDJump', const Duration(minutes: 3), {'StarSystem': 'Sol'}));
      expect(around(t), isEmpty);
      // Logged in anew in the same system, e.g. in Solo.
      t.apply(targeted(const Duration(minutes: 4), 'Jameson'));
      expect(around(t), ['Jameson']);
      t.apply(ev('LoadGame', const Duration(minutes: 5), {'Commander': 'Me'}));
      t.apply(
        ev('Location', const Duration(minutes: 6), {'StarSystem': 'Sol'}),
      );
      expect(around(t), isEmpty);
      // The game quit.
      t.apply(targeted(const Duration(minutes: 7), 'Jameson'));
      t.apply(ev('Shutdown', const Duration(minutes: 8)));
      expect(around(t), isEmpty);
      // Messages in other channels than local tell nothing about who is near.
      t.apply(
        ev('ReceiveText', const Duration(minutes: 9), {
          'From': '\$cmdr_decorated:#name=Erimus;',
          'Channel': 'squadron',
          'Message': 'o7',
        }),
      );
      expect(around(t), isEmpty);
    });

    test('the commanders around come with their ship and rank', () {
      final t = _tracker([
        targeted(const Duration(minutes: 1), 'Jameson'),
        ev('ReceiveText', const Duration(minutes: 2), {
          'From': '\$cmdr_decorated:#name=Erimus;',
          'Channel': 'local',
          'Message': 'o7',
        }),
      ]);
      final around = t.report.nearby;
      expect(around.map((n) => n.name), ['Erimus', 'Jameson']);
      expect(around.last.ship, 'anaconda');
      expect(around.last.rank, 'Deadly');
      expect(around.first.ship, isNull);
      // An older server tells only the keys and the times.
      final old = HostileReport.tryFromJson({
        'nearby': {'jameson': _t0.toIso8601String()},
      })!;
      expect(old.nearby.single.name, 'jameson');
      expect(old.nearby.single.seen, _t0);
    });

    test('the report reaches clients whole', () {
      final t = _tracker([
        crime(const Duration(minutes: 1), 'Jameson'),
        died(const Duration(minutes: 1), 'Jameson'),
      ]);
      final copy = HostileReport.tryFromJson(t.report.toJson())!;
      expect(copy.toJson(), t.report.toJson());
      final request = HostileRequestMessage.tryDecode(
        const HostileRequestMessage(HostileOp.clear, {
          'name': 'Jameson',
        }).encode(),
      )!;
      expect(request.op, HostileOp.clear);
      expect(request.params['name'], 'Jameson');
    });
  });

  group('friends', () {
    Map<String, dynamic> friend(
      final Duration after,
      final String name,
      final String status,
    ) => ev('Friends', after, {'Name': name, 'Status': status});
    Map<String, FriendStatus> statuses(final HostileTracker t) => {
      for (final f in t.report.friends) f.name: f.status,
    };

    test('old journals add friends and remove lost ones, nothing newer', () {
      final t = _tracker([
        // Known from the session running now: stays as it is.
        friend(const Duration(hours: 2), 'Kayahr', 'Online'),
        friend(const Duration(hours: 2), 'Mallory', 'Online'),
      ]);
      expect(
        t.takeOldFriends([
          friend(const Duration(minutes: 1), 'Zed', 'Online'),
          friend(const Duration(minutes: 2), 'Zed', 'Offline'),
          friend(const Duration(minutes: 3), 'Alice', 'Requested'),
          friend(const Duration(minutes: 4), 'Bob', 'Online'),
          friend(const Duration(minutes: 5), 'Bob', 'Lost'),
          // Older than what the running session said.
          friend(const Duration(minutes: 6), 'Kayahr', 'Offline'),
          friend(const Duration(minutes: 7), 'Mallory', 'Lost'),
        ]),
        isTrue,
      );
      expect(statuses(t), {
        'Kayahr': FriendStatus.online,
        'Mallory': FriendStatus.online,
        'Alice': FriendStatus.requested,
        // Online days ago says nothing about now.
        'Zed': FriendStatus.unknown,
      });
      // Read again: nothing new.
      expect(
        t.takeOldFriends([
          friend(const Duration(minutes: 2), 'Zed', 'Offline'),
        ]),
        isFalse,
      );
    });

    test('as the journal tells, online first', () {
      final t = _tracker([
        friend(const Duration(minutes: 1), 'Zed', 'Online'),
        friend(const Duration(minutes: 1), 'Kayahr', 'Online'),
        friend(const Duration(minutes: 2), 'Alice', 'Requested'),
        friend(const Duration(minutes: 3), 'Bob', 'Online'),
        friend(const Duration(minutes: 4), 'Bob', 'Offline'),
      ]);
      expect(t.report.friends.map((f) => f.name), [
        'Kayahr',
        'Zed',
        'Alice',
        'Bob',
      ]);
      expect(statuses(t)['Bob'], FriendStatus.offline);
      expect(t.report.friends.last.at, _t0.add(const Duration(minutes: 4)));

      // Accepted: a friend, but not said to be online.
      t.apply(friend(const Duration(minutes: 5), 'Alice', 'Added'));
      expect(statuses(t)['Alice'], FriendStatus.unknown);
      // Removed in the game, or a request declined.
      t.apply(friend(const Duration(minutes: 6), 'Zed', 'Lost'));
      t.apply(friend(const Duration(minutes: 6), 'Alice', 'Declined'));
      expect(statuses(t).keys, ['Kayahr', 'Bob']);

      // A new login: who was online then is not known now.
      t.apply(ev('LoadGame', const Duration(minutes: 7), {'Commander': 'Me'}));
      expect(statuses(t), {
        'Bob': FriendStatus.unknown,
        'Kayahr': FriendStatus.unknown,
      });

      t.apply(friend(const Duration(minutes: 8), 'KAYAHR', 'Lost'));
      expect(statuses(t).keys, ['Bob']);
      final copy = HostileReport.tryFromJson(t.report.toJson())!;
      expect(copy.friends.single.name, 'Bob');
    });
  });

  group('database', () {
    sqfliteFfiInit();
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('edna_cmdrs_'));
    tearDown(() => dir.deleteSync(recursive: true));

    late VisitedSystems store;
    late CommanderDb commanders;
    Future<void> close() async {
      await commanders.written;
      await store.close();
    }

    Future<CommanderDb> open() async {
      store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
      return commanders = (await store.commanders())!;
    }

    test('remembers hostiles and clearing between runs', () async {
      final events = [
        targeted(Duration.zero, 'Jameson'),
        crime(const Duration(minutes: 1), 'Jameson'),
        died(const Duration(minutes: 1), 'Jameson'),
      ];
      final db = await open();
      // What happens before the database is open is kept too.
      final first = _tracker(events.take(2));
      await first.attach(db);
      first.apply(events.last);
      // The journal read again adds nothing.
      for (final e in events) {
        first.apply(e);
      }
      await close();

      final again = await open();
      expect((await again.encounters()).length, 2);
      final second = HostileTracker();
      expect(await second.attach(again), isTrue);
      expect(second.report.hostiles.single.name, 'Jameson');
      expect(second.commander('JAMESON')!.rank, 'Elite');

      second.clearAll(DateTime.now().toUtc());
      await close();
      final last = await open();
      final third = HostileTracker();
      await third.attach(last);
      expect(third.report.hostiles, []);
      // What attaching writes is done before the directory goes.
      await close();
    });

    test('remembers friends, as unknown, until removed', () async {
      final db = await open();
      final first = _tracker([
        ev('Friends', const Duration(minutes: 1), {
          'Name': 'Kayahr',
          'Status': 'Online',
        }),
        ev('Friends', const Duration(minutes: 1), {
          'Name': 'Alice',
          'Status': 'Requested',
        }),
      ]);
      await first.attach(db);
      await close();

      final again = await open();
      final second = HostileTracker();
      await second.attach(again);
      expect(
        {for (final f in second.report.friends) f.name: f.status},
        {'Alice': FriendStatus.requested, 'Kayahr': FriendStatus.unknown},
      );
      second.apply(
        ev('Friends', const Duration(minutes: 9), {
          'Name': 'Kayahr',
          'Status': 'Lost',
        }),
      );
      await close();

      final last = await open();
      expect((await last.friends()).map((f) => f.name), ['Alice']);
      await close();
    });

    test('takes over the database of before, and leaves it', () async {
      final file = File('${dir.path}/commanders.db');
      final old = await databaseFactoryFfi.openDatabase(
        file.path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE commander (key TEXT PRIMARY KEY, name TEXT NOT '
              'NULL, first_seen INTEGER, last_seen INTEGER NOT NULL, '
              'last_system TEXT, ship TEXT, rank TEXT, cleared_at INTEGER)',
            );
            // The first version had no friends.
            await db.execute(
              'CREATE TABLE encounter (key TEXT NOT NULL, name TEXT NOT NULL, '
              'at INTEGER NOT NULL, kind TEXT NOT NULL, system TEXT, detail '
              'TEXT, PRIMARY KEY (key, at, kind))',
            );
          },
        ),
      );
      final at = DateTime.now().millisecondsSinceEpoch;
      await old.insert('commander', {
        'key': 'jameson',
        'name': 'Jameson',
        'last_seen': at,
        'rank': 'Elite',
      });
      await old.insert('encounter', {
        'key': 'jameson',
        'name': 'Jameson',
        'at': at,
        'kind': 'killedYou',
      });
      await old.close();
      final db = await open();
      expect((await db.commanders()).single.rank, 'Elite');
      expect((await db.encounters()).single.kind, EncounterKind.killedYou);
      expect(await db.friends(), isEmpty);
      await close();
      expect(file.existsSync(), isTrue);
    });
  });

  group('alert', () {
    final hostile = HostileCommander(
      name: 'Jameson',
      reason: HostileReason.killedUnlawfully,
      since: _t0,
    );

    testWidgets('shows for 5 s, every 30 s while they are near', (
      tester,
    ) async {
      // Blinking, as in the app.
      HudFx.still = false;
      addTearDown(() => HudFx.still = true);
      var now = _t0;
      var report = HostileReport(
        hostiles: [hostile],
        nearby: [NearbyCommander(name: 'Jameson', seen: _t0)],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HostileAlert(
            report: () => report,
            now: () => now,
            child: const SizedBox.expand(),
          ),
        ),
      );
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: find.byKey(const ValueKey('hostile-alert')),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity;
      await tester.pump();
      expect(find.text('Hostile CMDR Jameson in this system'), findsOneWidget);
      expect(opacity(), 1);

      Future<void> at(final int seconds) async {
        now = _t0.add(Duration(seconds: seconds));
        await tester.pump(const Duration(seconds: 1));
      }

      await at(6);
      expect(opacity(), 0);
      await at(30);
      expect(opacity(), 1);
      await at(36);
      expect(opacity(), 0);
      // They left: no more warnings.
      report = HostileReport(hostiles: [hostile]);
      await at(60);
      expect(opacity(), 0);
    });
  });
}
