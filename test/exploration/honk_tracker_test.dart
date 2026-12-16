import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/honk_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Captures the exact input sequence without depending on the trained weights.
class _RecordingModel implements HonkModel {
  List<Map<String, dynamic>>? received;
  Set<int>? before;

  @override
  HonkPrediction? predict({
    required Map<String, dynamic> honk,
    required Iterable<Map<String, dynamic>> scans,
    Set<int> planetsBeforeHonk = const {},
  }) {
    before = planetsBeforeHonk.toSet();
    received = scans.toList();
    return null;
  }
}

void main() {
  final time = DateTime.utc(2026, 12, 16, 1, 52, 51);
  const address = 149056997059;
  final honk = <String, dynamic>{
    'event': 'FSSDiscoveryScan',
    'timestamp': time.toIso8601String(),
    'SystemAddress': address,
    'BodyCount': 81,
  };
  Map<String, dynamic> scan(int id, int seconds, {String type = 'AutoScan'}) =>
      {
        'event': 'Scan',
        'timestamp': time.add(Duration(seconds: seconds)).toIso8601String(),
        'SystemAddress': address,
        'ScanType': type,
        'BodyID': id,
      };

  late HonkTracker tracker;
  late _RecordingModel model;
  setUp(() {
    tracker = HonkTracker();
    model = _RecordingModel();
  });
  bool apply(Map<String, dynamic> event) =>
      tracker.apply(event, address: address, complete: false);

  test('refreshes for late companions, automatic planets and clusters', () {
    final planet = {...scan(11, 0), 'PlanetClass': 'Rocky body'};
    final cluster = {...scan(4, 0), 'BodyName': 'A A Belt Cluster 1'};
    final primary = {...scan(1, 0), 'StarType': 'F'};
    final companion = {...scan(2, 1, type: 'Detailed'), 'StarType': 'F'};
    final secondPlanet = {...scan(12, 1), 'PlanetClass': 'Icy body'};
    final lateCluster = {...scan(5, 5), 'BodyName': 'A A Belt Cluster 2'};
    expect(apply(planet), isFalse);
    expect(apply(honk), isTrue);
    expect(apply(cluster), isTrue);
    expect(tracker.ready, isFalse);
    tracker.predict(model);
    expect(model.received, isNull);

    expect(apply(primary), isTrue);
    expect(tracker.ready, isTrue);
    tracker.predict(model);
    expect(model.received, [planet, cluster, primary]);
    expect(apply(companion), isTrue);
    expect(apply(secondPlanet), isTrue);
    expect(apply(lateCluster), isTrue);
    expect(apply({...secondPlanet, 'PlanetClass': 'Rocky body'}), isFalse);
    expect(apply({...lateCluster, ...scan(6, 6)}), isFalse);
    tracker.predict(model);
    expect(model.before, {11});
    expect(model.received, [
      planet,
      cluster,
      primary,
      companion,
      secondPlanet,
      lateCluster,
    ]);
  });

  test('a delayed honk keeps the arrival star and its first measurement', () {
    final first = {...scan(0, -125, type: 'Basic'), 'StarType': 'K'};
    expect(apply(first), isFalse);
    expect(apply({...scan(0, -2), 'StarType': 'G'}), isFalse);
    expect(apply(honk), isTrue);
    expect(tracker.ready, isTrue);
    expect(apply({...honk, 'timestamp': scan(0, 3)['timestamp']}), isFalse);
    expect(apply({...scan(1, 6), 'StarType': 'M'}), isFalse);
    tracker.predict(model);
    expect(model.received, [first]);
  });

  test('ignores malformed IDs and nonautomatic planets and clusters', () {
    expect(apply(honk), isTrue);
    for (final id in [null, -1, '1']) {
      expect(apply({...scan(1, 0), 'StarType': 'F', 'BodyID': id}), isFalse);
    }
    for (final type in ['Basic', 'Detailed']) {
      final record = scan(2, 1, type: type);
      expect(apply({...record, 'PlanetClass': 'Water world'}), isFalse);
      expect(apply({...record, 'BodyName': 'A Belt Cluster 1'}), isFalse);
    }
    expect(apply(scan(2, 1)), isFalse);
    expect(apply({...scan(2, 1, type: 'NavBeacon'), 'StarType': 'M'}), isFalse);
    expect(tracker.ready, isFalse);
  });
}
