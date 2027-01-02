import 'package:edna/commander/commander.dart' show Commander;
import 'package:edna/fleet/fleet.dart';
import 'package:edna/fleet/fleet_manifest.dart';
import 'package:edna/fleet/sourced.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/status/fleet_page.dart';
import 'package:edna/player_state/player_state.dart' show PlayerPart;
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The journal told of the fleet at this time, unless a test says otherwise.
final t0 = DateTime.now().toUtc().subtract(const Duration(hours: 5));
DateTime after(final int minutes) => t0.add(Duration(minutes: minutes));

Map<String, dynamic> ev(
  final String n,
  final Map<String, dynamic> m, [
  final int minutes = 0,
]) => {'timestamp': after(minutes).toIso8601String(), 'event': n, ...m};

FleetManifest journal() => FleetManifest()
  ..apply(
    ev('LoadGame', {'Ship': 'Krait_MkII', 'ShipID': 1, 'ShipName': 'Wind'}),
  )
  ..apply(
    ev('StoredShips', {
      'StationName': 'Jameson Memorial',
      'MarketID': 7,
      'StarSystem': 'Shinrarta Dezhra',
      'ShipsHere': [
        {'ShipID': 3, 'ShipType': 'anaconda', 'Name': 'Big', 'Value': 100},
      ],
      'ShipsRemote': [
        {
          'ShipID': 5,
          'ShipType': 'python',
          'StarSystem': 'Sol',
          'TransferPrice': 10,
          'TransferTime': 600,
          'Value': 50,
          'Hot': true,
        },
      ],
    }),
  );

const _current = CapiShip(id: 1, type: 'Krait_MkII', current: true);
const _big = CapiShip(
  id: 3,
  type: 'Anaconda',
  name: 'big',
  system: 'Shinrarta Dezhra',
  station: 'Jameson Memorial',
);
CapiShip python(final String system) =>
    CapiShip(id: 5, type: 'Python', system: system, station: 'Abraham Lincoln');

Fleet combined(
  final List<CapiShip> frontier,
  final int minutes, [
  final FleetManifest? manifest,
]) => Fleet.combine(
  journal: manifest ?? journal(),
  frontier: frontier,
  frontierAt: after(minutes),
);

OwnedShip ship(final Fleet fleet, final int id) =>
    fleet.ships.singleWhere((s) => s.id == id);

Iterable<int> contradictions(final Fleet fleet) => fleet.ships
    .where(
      (s) =>
          s.contradictedName != null ||
          s.contradictedPlace != null ||
          s.unlistedAt != null,
    )
    .map((s) => s.id);

void main() {
  group('a value with its sources', () {
    bool same(final String a, final String b) => a == b;
    Sourced<String> value(final int? journalAt, final int? frontierAt) =>
        Sourced(
          journal: 'J',
          journalAt: journalAt == null ? null : after(journalAt),
          frontier: 'F',
          frontierAt: frontierAt == null ? null : after(frontierAt),
        );

    test('is contradicted only by a newer answer of Frontier', () {
      expect(value(0, 10).shown, 'F');
      expect(value(0, 10).contradicted(same), 'J');
      // Outdated, or asked so soon that it may tell the state before.
      for (final minutes in [-10, 0, 1]) {
        expect(value(0, minutes).shown, 'J');
        expect(value(0, minutes).contradicted(same), isNull);
      }
      // Without both times nobody knows which is newer.
      expect(value(null, 10).contradicted(same), isNull);
      expect(value(0, null).contradicted(same), isNull);
      expect(value(0, 10).contradicted((_, _) => true), isNull);
    });

    test('of one source is that one', () {
      expect(const Sourced<String>(frontier: 'F').shown, 'F');
      expect(
        Sourced<String>(
          journal: 'J',
          journalAt: t0,
          frontierAt: after(9),
        ).shown,
        'J',
      );
    });
  });

  group('the combined fleet', () {
    test('agrees where both tell the same, whatever the case', () {
      final fleet = combined([_current, _big, python('SOL')], 60);
      expect(fleet.ships.map((s) => s.id), [1, 3, 5]);
      expect(contradictions(fleet), isEmpty);
      expect(fleet.ships.first.current, isTrue);
      // The journal names no station for ships elsewhere: Frontier does.
      expect(ship(fleet, 5).station, 'Abraham Lincoln');
    });

    test('shows a newer answer of Frontier, and what the journal said', () {
      final fleet = combined([_current, _big, python('Lave')], 60);
      expect(contradictions(fleet), [5]);
      expect(ship(fleet, 5).system, 'Lave');
      expect(ship(fleet, 5).contradictedPlace!.system, 'Sol');
    });

    test('takes an older answer of Frontier for outdated', () {
      final fleet = combined([_current, _big, python('Lave')], -30);
      expect(contradictions(fleet), isEmpty);
      expect(ship(fleet, 5).system, 'Sol');
      expect(ship(fleet, 5).station, isNull);
    });

    test('a redeemed ship is stored where it was handed over', () {
      final manifest = journal()
        ..apply(
          ev('Docked', {
            'MarketID': 127000256,
            'StarSystem': 'Benapus',
            'StationName': r'$Operations_Runner_Name:#index=1;',
            'StationName_Localised': 'Frontline Runner',
          }, 30),
        )
        ..apply(
          ev('ShipRedeemed', {'ShipType': 'mandalay', 'NewShipID': 31}, 31),
        );
      expect(FleetManifest.events, contains('ShipRedeemed'));
      final ship = manifest.ships.singleWhere((s) => s.id == 31);
      expect(ship.type, 'mandalay');
      expect(ship.system, 'Benapus');
      expect(ship.station, 'Frontline Runner');
      // It waits at the shipyard: the player still flies the other.
      expect(manifest.active?.id, isNot(31));
    });

    test('a swap after the answer of Frontier is no contradiction', () {
      final manifest = journal()
        ..apply(
          ev('ShipyardSwap', {
            'MarketID': 7,
            'ShipType': 'anaconda',
            'ShipID': 3,
            'StoreOldShip': 'krait_mkii',
            'StoreShipID': 1,
          }, 30),
        );
      // Asked before, and right after the swap.
      for (final minutes in [20, 30]) {
        final fleet = combined(
          [_current, _big, python('Sol')],
          minutes,
          manifest,
        );
        expect(contradictions(fleet), isEmpty);
        expect(fleet.ships.where((s) => s.current).single.id, 3);
        expect(ship(fleet, 1).system, 'Shinrarta Dezhra');
        expect(ship(fleet, 1).name.shown, 'Wind');
      }
      // Still so an hour later: another machine, or the journal is wrong.
      final fleet = combined([_current, _big, python('Sol')], 90, manifest);
      expect(contradictions(fleet), unorderedEquals([1, 3]));
      expect(fleet.ships.where((s) => s.current).single.id, 1);
      expect(ship(fleet, 3).contradictedPlace!.current, isTrue);
    });

    test('the ship boarded since the answer of Frontier is the current', () {
      final manifest = journal()
        ..apply(ev('Loadout', {'Ship': 'Krait_MkII', 'ShipID': 1}, 40));
      const flown = CapiShip(id: 3, type: 'Anaconda', current: true);
      for (final (minutes, id) in [(30, 1), (60, 3)]) {
        final fleet = combined([flown], minutes, manifest);
        expect(fleet.ships.where((s) => s.current).single.id, id);
      }
    });

    test('sold and bought ships', () {
      final manifest = journal()
        ..apply(ev('ShipyardSell', {'SellShipID': 5}, 30));
      // Sold after the answer: gone. Listed after it: bought back.
      expect(
        combined([_current, _big, python('Sol')], 20, manifest).ships.length,
        2,
      );
      expect(
        combined([_current, _big, python('Sol')], 60, manifest).ships.length,
        3,
      );
      // Not listed: gone elsewhere if the answer is newer, bought since if not.
      expect(contradictions(combined([_current, _big], 60)), [5]);
      expect(contradictions(combined([_current, _big], -30)), isEmpty);
      // Sold before the game listed the ships, which leaves it out.
      const old = CapiShip(id: 8, type: 'adder', system: 'Lave');
      expect(combined([_current, old], -30).ships.map((s) => s.id), [1, 3, 5]);
      expect(combined([_current, old], 30).ships.map((s) => s.id), contains(8));
      // An answer without ships says nothing.
      expect(contradictions(combined([], 60)), isEmpty);
    });

    test('a transferred ship is there once the time is up', () {
      final manifest = journal()
        ..apply(
          ev('ShipyardTransfer', {
            'ShipID': 5,
            'MarketID': 7,
            'TransferTime': 3600,
          }, 10),
        );
      // While under way Frontier may name either end.
      final fleet = combined([_current, _big, python('Sol')], 60, manifest);
      expect(contradictions(fleet), isEmpty);
      final moved = ship(fleet, 5);
      expect(moved.system, 'Shinrarta Dezhra');
      expect(moved.travelling(after(60)), isTrue);
      expect(moved.travelling(after(71)), isFalse);
      expect(
        contradictions(combined([_current, _big, python('Sol')], 90, manifest)),
        [5],
      );
    });

    test('ships aboard the own carrier are where it is', () {
      final manifest = FleetManifest()
        ..apply(ev('CarrierStats', {'CarrierID': 34, 'Callsign': 'ABC-123'}))
        ..apply(
          ev('StoredShips', {
            'MarketID': 34,
            'StationName': 'ABC-123',
            'StarSystem': 'Sol',
            'ShipsHere': [
              {'ShipID': 2, 'ShipType': 'asp'},
            ],
          }),
        )
        ..apply(
          ev('CarrierLocation', {'CarrierID': 34, 'StarSystem': 'Lave'}, 60),
        );
      CapiShip asp(final String station) =>
          CapiShip(id: 2, type: 'Asp', system: 'Sol', station: station);
      // Frontier may still name the system it was put aboard in.
      final aboard = combined([asp('ABC-123')], 120, manifest);
      expect(contradictions(aboard), isEmpty);
      expect(aboard.ships.single.system, 'Lave');
      final elsewhere = combined([asp('Abraham Lincoln')], 120, manifest);
      expect(contradictions(elsewhere), [2]);
      // Older than the jump of the carrier.
      expect(
        contradictions(combined([asp('Abraham Lincoln')], 30, manifest)),
        isEmpty,
      );
    });

    test('a suit or an SRV is no ship', () {
      final manifest = journal()
        ..apply(
          ev('LoadGame', {'Ship': 'UtilitySuit_Class1', 'ShipID': 4293000001}),
        )
        ..apply(ev('LoadGame', {'Ship': 'TestBuggy', 'ShipID': 99}));
      expect(manifest.active!.id, 1);
    });

    test('stored modules, and JSON round trips', () {
      final manifest = journal()
        ..apply(
          ev('StoredModules', {
            'StationName': 'X',
            'StarSystem': 'Sol',
            'Items': [
              {
                'Name': r'$int_engine_size5_class5_name;',
                'Name_Localised': 'Drive',
                'BuyPrice': 7,
                'EngineerModifications': 'x',
              },
              {'Name': 'y', 'InTransit': true},
            ],
          }),
        )
        ..apply(ev('ShipyardSell', {'SellShipID': 3}));
      expect(manifest.modules.map((m) => m.engineered), [true, false]);
      expect(manifest.modules.last.inTransit, isTrue);
      expect(FleetManifest(manifest.toJson()).toJson(), manifest.toJson());
      final fleet = combined([_current, python('Lave')], 60, manifest);
      expect(Fleet.tryFromJson(fleet.toJson())!.toJson(), fleet.toJson());
    });
  });

  test('the session combines both, but not those of two commanders', () {
    final session = SessionStorage()..clear();
    addTearDown(session.clear);
    session.player.commander.apply(
      ev('Commander', {'FID': 'F1', 'Name': 'Jameson'}),
    );
    session.cmdr = session.player.commander.commander;
    CapiState capi(final String name) => CapiState(
      status: CapiStatus.ok,
      commander: name,
      ships: [_current, _big, python('Lave')],
      updated: after(60),
    );
    session.player.fleet = journal();
    session.showPlayer(session.player, {PlayerPart.fleet});
    expect(ship(session.fleet, 5).system, 'Sol');
    session.setCapi(capi('JAMESON'));
    expect(ship(session.fleet, 5).system, 'Lave');
    // Clients are sent the result.
    final sent = StateSections.instance.produceAll();
    final before = session.fleet.toJson();
    session.clear();
    expect(session.fleet.isEmpty, isTrue);
    StateSections.instance.applyAll(sent);
    expect(session.fleet.toJson(), before);

    session.cmdr = const Commander(fid: 'F1', name: 'Jameson');
    session.player.fleet = journal();
    session.showPlayer(session.player, {PlayerPart.fleet});
    session.setCapi(capi('Somebody else'));
    expect(ship(session.fleet, 5).system, 'Sol');
  });

  Future<void> show(final WidgetTester tester, final Fleet fleet) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FleetView(state: const CapiState(), fleet: fleet),
          ),
        ),
      );

  testWidgets('without Frontier the ships of the journal are listed', (
    tester,
  ) async {
    await show(tester, Fleet.combine(journal: journal()));
    expect(find.byKey(const ValueKey('ship-1')), findsOneWidget);
    expect(find.text('Current ship'), findsOneWidget);
    expect(find.text('Python (hot)'), findsOneWidget);
    expect(find.text('Sol · transfer 10 min'), findsOneWidget);
    expect(find.textContaining('Journal'), findsNothing);
  });

  testWidgets('the modules of a stored ship are asked for', (tester) async {
    final session = SessionStorage()..clear();
    addTearDown(session.clear);
    session.player.ship
      ..apply(const {
        'timestamp': '2026-12-08T12:00:00Z',
        'event': 'Loadout',
        'Ship': 'python',
        'ShipID': 5,
        'Modules': [
          {'Slot': 'Armour', 'Item': 'python_armour_grade1'},
        ],
      })
      ..apply(const {
        'event': 'ShipyardSwap',
        'ShipType': 'adder',
        'ShipID': 1,
      });
    await show(
      tester,
      Fleet.combine(journal: journal(), fitted: session.player.ship.fitted),
    );
    // Not known for the current one: the button is there, but does nothing.
    final unknown = find.byKey(const ValueKey('ship-loadout-1'));
    expect(tester.widget<IconButton>(unknown).onPressed, isNull);
    expect(
      tester.widget<IconButton>(unknown).tooltip,
      startsWith('Loadout not known yet'),
    );
    await tester.tap(find.byKey(const ValueKey('ship-loadout-5')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ship-loadout-at')), findsOneWidget);
    expect(find.byKey(const ValueKey('copy-slef')), findsOneWidget);
  });

  testWidgets('the disabled loadout button does not open the map', (
    tester,
  ) async {
    final shown = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FleetView(
            state: const CapiState(),
            fleet: Fleet.combine(journal: journal()),
            onShowSystem: shown.add,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('ship-loadout-5')));
    await tester.pumpAndSettle();
    expect(shown, isEmpty);
    expect(find.byType(Dialog), findsNothing);
    await tester.tap(find.byKey(const ValueKey('ship-5')));
    expect(shown, ['Sol']);
  });

  testWidgets('a contradiction is told below what is shown', (tester) async {
    await show(tester, combined([_current, python('Lave')], 60));
    expect(find.text('Abraham Lincoln · Lave'), findsOneWidget);
    expect(find.text('Journal, 5 h ago: Sol'), findsOneWidget);
    expect(
      find.text('Not among your ships at Frontier, 4 h ago'),
      findsOneWidget,
    );
    await show(tester, combined([_current, python('Lave')], -30));
    expect(find.textContaining('ago'), findsNothing);
  });
}
