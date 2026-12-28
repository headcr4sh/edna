import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SystemStation site(
    int number,
    String type, {
    int parent = 1,
    String? subtype,
    bool primary = false,
    bool receiver = false,
  }) => SystemStation.fromJson({
    'name': 'Facility $number',
    'market_id': number,
    'station_type': type,
    'parent_body_id': parent,
    'subtype': subtype,
    'primary_port': primary ? 1 : 0,
    'link_receiver': receiver ? 1 : 0,
  });
  final port = site(1, 'Dodec');
  final bar = site(2, 'Installation', subtype: 'Space Bar');
  EconomyWeights weights(List<SystemStation> stations) => EconomyWeights(
    SystemMap(
      name: 'Example',
      stations: stations,
      bodies: const [
        SystemBody(
          id: 1,
          name: 'Example 1',
          kind: BodyKind.planet,
          subType: 'Earthlike body',
          tidallyLocked: true,
          parents: [BodyParent('Star', 0)],
        ),
      ],
    ),
    stations.first,
  );

  test('planned port receives links only in the site preview', () {
    final map = SystemMap(name: 'Example', stations: [bar]);
    final depot = ConstructionDepot(
      marketId: 55,
      updated: DateTime.utc(2026),
      plan: const FacilityData(type: 'Dodec', parentId: 1),
    );
    final model = EconomyWeights.forSite(map, depot);
    expect(
      model.estimates.firstWhere((e) => e.key == 'tourism').value.last.source,
      bar.name,
    );
    expect(map.stations, [bar]);
    expect(EconomyWeights.connections(map, const []), isEmpty);
    final second = EconomyWeights.forSite(
      SystemMap(name: 'Example', stations: [bar, port]),
      depot,
    );
    expect(
      second.estimates
          .expand((e) => e.value)
          .where((term) => term.source == bar.name),
      isEmpty,
    );
  });

  test('a primary tie leaves both ranks open but keeps estimated weights', () {
    final model = weights([site(1, 'Outpost', subtype: 'Commercial')]);
    expect(model.primaryEconomy, isNull);
    expect(model.secondaryEconomy, isNull);
    expect(model.estimates, hasLength(4));
  });

  test('a link resolves a model tie independently of journal weights', () {
    final station = SystemStation.fromJson({
      'name': 'Port',
      'station_type': 'Dodec',
      'market_id': 1,
      'parent_body_id': 1,
      'economy': r'$economy_Agri;',
      'economies': [
        {'Name': 'Agriculture', 'Proportion': 4},
        {
          'Name': r'$economy_Tourism;',
          'Name_Localised': 'Tourism',
          'Proportion': 1.2,
        },
        {'Name': r'$economy_HighTech;', 'Proportion': 1.2},
      ],
    });
    expect(station.secondaryEconomy, isNull);
    expect(weights([station]).secondaryEconomy, isNull);
    expect(weights([station, bar]).secondaryEconomy, 'Tourism');
  });

  test('journal tokens and locked Earth-like agriculture', () {
    final model = weights([port, bar]);
    expect(model.breakdown('Military', 1).single.reason, 'Earthlike body');
    final outpost = site(3, 'Outpost', subtype: 'Military');
    expect(
      weights([outpost]).breakdown('Military', 1).single.reason,
      'Base weight',
    );
    final terms = model.breakdown(r'$economy_Agri;', 1.4);
    expect(terms.map((t) => t.points), [180, -40]);
    expect(model.breakdown(r'$economy_HighTech;', 1.4).map((t) => t.points), [
      140,
    ]);
    expect(model.breakdown('Unknown', 1), isEmpty);
    expect(weights([port]).breakdown('Tourism', 1.4).map((t) => t.points), [
      140,
    ]);
  });

  test(
    'map connections agree with station details for orbital and surface senders',
    () {
      final settlement = site(
        5,
        'OnFootSettlement',
        subtype: 'Agriculture • Small',
      );
      final remote = site(3, 'Orbis', parent: 2);
      final stations = [bar, port, remote, settlement];
      final map = weights(stations).map;
      final edges = EconomyWeights.connections(map, const []);
      expect(edges, hasLength(4));
      for (final sender in [bar, settlement]) {
        final outgoing = EconomyWeights(map, sender).outgoing;
        expect(
          edges
              .where((edge) => edge.source == sender)
              .map((edge) => (edge.target, edge.economy)),
          unorderedEquals(outgoing.map((link) => (link.target, link.economy))),
        );
      }
      expect(
        edges.where((edge) => edge.source.surface).map((edge) => edge.economy),
        ['agriculture', 'agriculture'],
      );
    },
  );

  test('sender explains the strong link total and flat remote link', () {
    final remote = site(3, 'Orbis', parent: 2);
    final links = weights([bar, port, remote]).outgoing;
    expect(links.map((l) => l.target.marketId), [1, 3]);
    expect(links.first.economy, 'tourism');
    expect(links.first.strong, isTrue);
    expect(links.last.strong, isFalse);
    expect(links.first.terms.map((t) => t.points), [80, 40]);
    expect(links.last.terms.single.points, 5);
    expect(links.last.terms.single.reason, 'Weak link');
    final incoming = weights([port, bar, remote]).breakdown('Tourism', 2.6);
    expect(incoming.last, (
      reason: 'Strong link',
      points: 120.0,
      source: bar.name,
    ));
  });

  test('water world bonus applies to ports but not fixed settlements', () {
    const map = SystemMap(
      name: 'Example',
      bodies: [
        SystemBody(
          id: 1,
          name: 'Example 1',
          kind: BodyKind.planet,
          subType: 'Water world',
        ),
      ],
    );
    final settlement = site(
      2,
      'OnFootSettlement',
      subtype: 'Agriculture • Small',
    );
    expect(
      EconomyWeights(map, port).breakdown('Agri', 1.4).map((t) => t.points),
      [140],
    );
    expect(
      EconomyWeights(map, settlement).breakdown('Agri', 1).single.points,
      100,
    );
  });

  test(
    'local and remote space bars contribute separately, without inventing a new journal total',
    () {
      final terms = weights([
        port,
        bar,
        site(3, 'Installation', subtype: 'Space Bar', parent: 2),
        site(4, 'Installation', subtype: 'Communication'),
      ]).breakdown(r'$economy_Tourism;', 1.4);
      expect(terms.map((t) => t.points), [140, 120, 5, -125]);
      expect(terms[1].source, bar.name);
      expect(terms[2].source, 'Facility 3');
      expect(terms.last.reason, 'Unknown factors');
    },
  );

  test(
    'unresolved ties receive no local links, primary or chosen receiver wins',
    () {
      for (final choice in [
        port,
        site(1, 'Dodec', primary: true),
        site(1, 'Dodec', receiver: true),
      ]) {
        final terms = weights([
          choice,
          site(4, 'Orbis'),
          bar,
        ]).breakdown('Tourism', 1.4);
        expect(terms.any((t) => t.source == bar.name), choice != port);
      }
    },
  );

  test('local ground port relays a settlement once', () {
    final terms = weights([
      port,
      site(2, 'CraterPort'),
      site(3, 'OnFootSettlement', subtype: 'Tourist • Small'),
    ]).breakdown('Tourism', 4.2);
    expect(terms.where((t) => t.reason == 'Strong link').map((t) => t.source), [
      'Facility 2',
      'Facility 3',
    ]);
    expect(terms.last.reason, isNot('Unknown factors'));
  });
}
