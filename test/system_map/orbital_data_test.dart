import 'dart:convert';

import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/system_map/body_tree.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a client receives the orbit and scan time of a nested barycentre', () {
    final tracker = SystemTracker();
    void read(Map<String, Object> event) {
      tracker.apply(
        PlayerJournalEventRecord.fromJson({
          'timestamp': '2026-12-13T23:59:58Z',
          'StarSystem': 'Test',
          ...event,
        }),
      );
    }

    read({'event': 'Location', 'SystemAddress': 42});
    read({
      'event': 'ScanBaryCentre',
      'BodyID': 1,
      'OrbitalPeriod': 172800,
      'SemiMajorAxis': 149597870700,
      'Eccentricity': 0.3,
      'OrbitalInclination': -17,
      'Periapsis': 125,
      'AscendingNode': -64,
      'MeanAnomaly': 31,
    });
    read({
      'event': 'Scan',
      'BodyName': 'Test A',
      'BodyID': 2,
      'StarType': 'M',
      'Parents': [
        {'Null': 1},
        {'Null': 0},
      ],
    });
    final map = SystemMap.tryFromJson(jsonDecode(jsonEncode(tracker.toMap())))!;
    final binary = BodyTree.orbital(map.bodies).roots.single.children.single;
    expect(binary.children.single.body.id, 2);
    final body = binary.body;
    expect(body.kind, BodyKind.barycentre);
    expect(body.orbitalPeriodDays, 2);
    expect(body.semiMajorAxisAu, 1);
    expect(body.eccentricity, 0.3);
    expect(body.orbitalInclination, -17);
    expect(body.argumentOfPeriapsis, 125);
    expect(body.ascendingNode, -64);
    expect(body.meanAnomaly, 31);
    expect(body.anomalyEpoch, DateTime.utc(2026, 12, 13, 23, 59, 58));
  });

  test('merge keeps the anomaly and its epoch from the same observation', () {
    final catalogue = SystemBody.fromEdsm({
      'name': 'Test 1',
      'type': 'Planet',
      'bodyId': 1,
      'updateTime': '2026-12-01 01:02:03',
      'semiMajorAxis': 0.5,
      'orbitalPeriod': 20,
    })!;
    expect(catalogue.anomalyEpoch, isNull);
    const scan = {
      'event': 'Scan',
      'BodyName': 'Test 1',
      'BodyID': 1,
      'PlanetClass': 'Rocky body',
      'timestamp': '2026-12-14T01:00:00+01:00',
    };
    final measured = catalogue.merge(
      SystemBody.fromScan({...scan, 'MeanAnomaly': 0})!,
    );
    final partial = measured.merge(
      SystemBody.fromScan({...scan, 'timestamp': '2026-12-14T04:30:00Z'})!,
    );
    expect(partial.meanAnomaly, 0);
    expect(partial.anomalyEpoch, DateTime.utc(2026, 12, 14));
    expect(partial.semiMajorAxisAu, 0.5);
    expect(partial.orbitalPeriodDays, 20);
    final undated = partial.merge(
      SystemBody.fromScan({...scan, 'MeanAnomaly': 12, 'timestamp': '?'})!,
    );
    expect(undated.meanAnomaly, 12);
    expect(undated.anomalyEpoch, isNull);
    expect(SystemBody.tryFromJson(undated.toJson())!.anomalyEpoch, isNull);
  });
}
