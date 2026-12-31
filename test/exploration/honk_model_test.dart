import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/honk_tracker.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Journal extends PlayerJournalEventRecordSource {
  final events = StreamController<PlayerJournalEventRecord>();

  @override
  Stream<PlayerJournalEventRecord> stream() => events.stream;

  void add(Map<String, dynamic> event, {bool endsReplay = false}) {
    events.add(
      PlayerJournalEventRecord.fromJson(event)..endsReplay = endsReplay,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixtures =
      (jsonDecode(
                File(
                  'test/exploration/fixtures/honk_model.json',
                ).readAsStringSync(),
              )
              as List)
          .cast<Map<String, dynamic>>();
  late HonkModel model;
  setUpAll(() async {
    model = HonkModel.fromJson(
      await rootBundle.loadString('assets/honk-model.json'),
    );
  });

  for (final example in fixtures) {
    test('matches the training implementation for ${example['name']}', () {
      final honk = example['honk'] as Map<String, dynamic>;
      final scans = (example['scans'] as List).cast<Map<String, dynamic>>();
      final features = honkFeatures(honk: honk, scans: scans);
      final expected = (example['features'] as List).cast<num?>();
      expect(features, hasLength(expected.length));
      for (final (i, value) in expected.indexed) {
        expect(
          features![i],
          value == null
              ? isNaN
              : closeTo(value, 1e-12 * math.max(1, value.abs())),
          reason: 'feature $i',
        );
      }
      final scores = model.predict(honk: honk, scans: scans)!.toJson();
      expect(scores.keys, unorderedEquals((example['expected'] as Map).keys));
      for (final field in scores.keys) {
        expect(
          scores[field],
          closeTo(example['expected'][field] as num, 1e-12),
        );
      }
    });
  }

  test(
    'paired clients accept legacy scores and validate ammonia when present',
    () {
      const legacy = {'elw': .04, 'terraformable': .76, 'water': .38};
      final old = HonkPrediction.tryFromJson(legacy)!;
      expect(old.ammonia, isNull);
      expect(old.toJson(), legacy);
      for (final value in [0, .03, 1]) {
        final scores = {...legacy, 'ammonia': value};
        expect(HonkPrediction.tryFromJson(scores)!.toJson(), scores);
      }
      for (final value in [null, -.01, 1.01, '0.5']) {
        expect(
          HonkPrediction.tryFromJson({...legacy, 'ammonia': value}),
          isNull,
        );
      }
    },
  );

  test('paired clients validate both overlapping Earth-like subtypes', () {
    const scores = {
      'elw': .04,
      'terraformable': .76,
      'water': .38,
      'ammonia': .07,
      'ringedElw': .04,
      'elwMoon': .03,
    };
    expect(HonkPrediction.tryFromJson(scores)!.toJson(), scores);
    for (final key in ['ringedElw', 'elwMoon']) {
      for (final value in [null, -.01, .041, double.nan, '0.003']) {
        expect(HonkPrediction.tryFromJson({...scores, key: value}), isNull);
      }
    }
  });

  test('subtypes require unresolved bodies and no known Earth-like', () {
    final example = fixtures.firstWhere(
      (e) => e['name'] == 'Planetary auto scan',
    );
    final honk = example['honk'] as Map<String, dynamic>;
    final scans = (example['scans'] as List).cast<Map<String, dynamic>>();
    final world = {...scans.last, 'PlanetClass': 'Earthlike body'};
    for (final prediction in [
      model.predict(honk: {...honk, 'BodyCount': 2}, scans: scans),
      model.predict(honk: honk, scans: [scans.first, world]),
    ]) {
      expect(
        prediction!.toJson().keys,
        unorderedEquals(['elw', 'terraformable', 'water', 'ammonia']),
      );
    }
  });

  test(
    'scores the honk and accepts late companion stars only in this visit',
    () {
      final fixture = fixtures[1];
      final honk = fixture['honk'] as Map<String, dynamic>;
      final scans = (fixture['scans'] as List).cast<Map<String, dynamic>>();
      final address = honk['SystemAddress'] as int;
      final time = DateTime.parse(honk['timestamp'] as String);
      final tracker = HonkTracker();
      bool apply(Map<String, dynamic> e, {bool complete = false}) =>
          tracker.apply(e, address: address, complete: complete);

      expect(apply(scans.first), isFalse);
      expect(tracker.predict(model), isNull);
      expect(apply(honk), isTrue);
      final early = tracker.predict(model)!;
      expect(
        early.toJson(),
        model.predict(honk: honk, scans: [scans.first])!.toJson(),
      );

      expect(apply({...scans.last, 'SystemAddress': address + 1}), isFalse);
      expect(
        apply({
          ...scans.last,
          'timestamp': time.add(const Duration(seconds: 6)).toIso8601String(),
        }),
        isFalse,
      );
      expect(tracker.predict(model)!.toJson(), early.toJson());
      for (final star in scans.skip(1)) {
        expect(apply(star), isTrue);
      }
      final updated = tracker.predict(model)!;
      expect(
        updated.toJson(),
        model.predict(honk: honk, scans: scans)!.toJson(),
      );
      expect(updated.toJson(), isNot(early.toJson()));
      expect(
        HonkPrediction.tryFromJson(updated.toJson())!.toJson(),
        updated.toJson(),
      );
      expect(apply(scans.last), isFalse);

      expect(apply({'event': 'FSSAllBodiesFound'}, complete: true), isTrue);
      expect(tracker.predict(model), isNull);
      expect(apply(honk), isTrue);
      expect(tracker.predict(model), isNull);
      expect(apply({...scans.first, 'Radius': null}), isTrue);
      expect(tracker.predict(model), isNull);
      expect(tracker.apply({}, address: address + 1, complete: false), isTrue);
      expect(tracker.ready, isFalse);
    },
  );

  test(
    'the session updates the honk estimate for a late barycentre and clears it on completion',
    () async {
      final fixture = fixtures.firstWhere(
        (e) => e['name'] == 'Nested multiple',
      );
      final honk = fixture['honk'] as Map<String, dynamic>;
      final scans = (fixture['scans'] as List).cast<Map<String, dynamic>>();
      final address = honk['SystemAddress'] as int;
      final session = SessionStorage();
      final source = _Journal();
      final previous = GameWatch.processCheck;
      GameWatch.processCheck = () async => true;
      final published = Completer<void>();
      final revised = Completer<void>();
      final cleared = Completer<void>();
      HonkPrediction? initial;
      void observe() {
        if (session.bodyPrediction != null && !published.isCompleted) {
          published.complete();
        }
        if (initial != null &&
            session.bodyPrediction != null &&
            !identical(initial, session.bodyPrediction) &&
            !revised.isCompleted) {
          revised.complete();
        }
        if (published.isCompleted &&
            session.bodyPrediction == null &&
            !cleared.isCompleted) {
          cleared.complete();
        }
      }

      addTearDown(() async {
        session.removeListener(observe);
        session.clear();
        GameWatch.processCheck = previous;
        await source.events.close();
      });
      session.listenTo(source);
      session.addListener(observe);
      source.add({
        'event': 'Location',
        'StarSystem': fixture['name'],
        'SystemAddress': address,
        'StarPos': [0, 0, 0],
        'timestamp': scans.first['timestamp'],
      }, endsReplay: true);
      final stars = scans.where(isHonkStar);
      for (final star in stars) {
        source.add(star);
      }
      source.add(honk);

      await published.future.timeout(const Duration(seconds: 5));
      initial = session.bodyPrediction;
      expect(
        initial!.toJson(),
        model.predict(honk: honk, scans: stars)!.toJson(),
      );
      source.add(
        scans.singleWhere((scan) => scan['event'] == 'ScanBaryCentre'),
      );
      await revised.future.timeout(const Duration(seconds: 5));
      final encoded = StateSections.instance.produceAll()['bodyPrediction'];
      expect(encoded, model.predict(honk: honk, scans: scans)!.toJson());
      expect(encoded, contains('ringedElw'));
      expect(encoded, contains('elwMoon'));
      source.add({
        'event': 'FSSAllBodiesFound',
        'SystemAddress': address,
        'SystemName': fixture['name'],
        'Count': honk['BodyCount'],
        'timestamp': honk['timestamp'],
      });
      await cleared.future.timeout(const Duration(seconds: 5));
      expect(
        StateSections.instance.produceAll(),
        isNot(contains('bodyPrediction')),
      );
    },
  );
  test(
    'the original progress fraction respects journal order within a second',
    () {
      final fixture = fixtures.first;
      final primary = (fixture['scans'] as List).first as Map<String, dynamic>;
      final planet = <String, dynamic>{
        'event': 'Scan',
        'ScanType': 'AutoScan',
        'SystemAddress': primary['SystemAddress'],
        'timestamp': primary['timestamp'],
        'BodyID': 501,
        'PlanetClass': 'Rocky body',
        'MassEM': 1.0,
      };
      final weight =
          5 + math.log((primary['StellarMass'] as num) * 333073) / math.ln10;
      // One planet with unit Earth mass plus an unseen one of 0.1 Earth masses.
      for (final first in [false, true]) {
        final tracker = HonkTracker();
        final progress = (weight + (first ? 5 : 0)) / (weight + 5 + 4);
        final honk = <String, dynamic>{
          ...fixture['honk'] as Map<String, dynamic>,
          'Progress': progress,
          'BodyCount': 3,
        };
        final events = [primary, if (first) planet, honk, if (!first) planet];
        for (final event in events) {
          tracker.apply(
            event,
            address: honk['SystemAddress'] as int,
            complete: false,
          );
        }
        final before = {if (first) 501};
        final features = honkFeatures(
          honk: honk,
          scans: [primary, planet],
          planetsBeforeHonk: before,
        )!;
        expect(features[features.length - 2], closeTo(4, 1e-10));
        final p = model.predict(
          honk: honk,
          scans: [primary, planet],
          planetsBeforeHonk: before,
        )!;
        expect(tracker.predict(model)!.toJson(), p.toJson());
      }
    },
  );

  test(
    'manual planets and later survey events cannot change the honk estimate',
    () {
      final example = fixtures.first;
      final honk = example['honk'] as Map<String, dynamic>;
      final scans = (example['scans'] as List).cast<Map<String, dynamic>>();
      final world = <String, dynamic>{
        'SystemAddress': honk['SystemAddress'],
        'BodyID': 999,
        'PlanetClass': 'Earthlike body',
        'ScanType': 'Detailed',
        'event': 'Scan',
        'timestamp': honk['timestamp'],
        'MassEM': 1.0,
      };
      final later = DateTime.parse(
        honk['timestamp'] as String,
      ).add(const Duration(seconds: 6));
      final actual = model.predict(
        honk: honk,
        scans: [
          ...scans,
          world,
          {
            ...world,
            'ScanType': 'AutoScan',
            'timestamp': later.toIso8601String(),
          },
        ],
      );
      expect(
        actual!.toJson(),
        model.predict(honk: honk, scans: scans)!.toJson(),
      );
    },
  );

  test('a companion beyond the fourth still affects stellar measurements', () {
    final example = fixtures.firstWhere(
      (e) => e['name'] == 'Additional companions',
    );
    final honk = example['honk'] as Map<String, dynamic>;
    final scans =
        (example['scans'] as List)
            .cast<Map<String, dynamic>>()
            .where(isHonkStar)
            .toList()
          ..sort(
            (a, b) =>
                (b['StellarMass'] as num).compareTo(a['StellarMass'] as num),
          );
    final original = honkFeatures(honk: honk, scans: scans)!;
    final altered = [...scans]..last = {...scans.last, 'RotationPeriod': 123.0};
    final changed = honkFeatures(honk: honk, scans: altered)!;
    expect(changed[0], 6);
    expect(
      changed.indexed.any(
        (x) =>
            x.$2.isFinite && original[x.$1].isFinite && x.$2 != original[x.$1],
      ),
      isTrue,
    );
  });

  test('uses spectral properties and orbits of stellar parent groups only', () {
    final example = fixtures.firstWhere((e) => e['name'] == 'Nested multiple');
    final honk = example['honk'] as Map<String, dynamic>;
    final scans = (example['scans'] as List).cast<Map<String, dynamic>>();
    final stars = scans.where(isHonkStar).toList();
    final orbits = scans
        .where((scan) => scan['event'] == 'ScanBaryCentre')
        .toList();
    final tracker = HonkTracker();
    bool apply(Map<String, dynamic> e) => tracker.apply(
      e,
      address: honk['SystemAddress'] as int,
      complete: false,
    );
    expect(apply(orbits.first), isFalse);
    expect(apply(honk), isTrue);
    expect(tracker.ready, isFalse);
    for (final scan in stars) {
      expect(apply(scan), isTrue);
    }
    for (final orbit in orbits.skip(1)) {
      expect(apply(orbit), isTrue);
    }
    expect(apply(orbits.first), isFalse);
    expect(
      tracker.predict(model)!.toJson(),
      model.predict(honk: honk, scans: scans)!.toJson(),
    );

    final unwanted = {...orbits.first, 'BodyID': 987654};
    final unlinked = honkFeatures(honk: honk, scans: [...stars, unwanted])!;
    final linked = honkFeatures(honk: honk, scans: scans)!;
    expect(unlinked[0], linked[0]);
    expect(unlinked[288], isNaN);
    expect(linked[288], isPositive);
    final altered = [
      for (final star in stars)
        {
          ...star,
          'StarType': 'G',
          'Subclass': 3,
          'Luminosity': 'Vab',
          'OrbitalInclination': 42.0,
        },
      for (final orbit in orbits) {...orbit, 'OrbitalInclination': 23.0},
    ];
    final row = honkFeatures(honk: honk, scans: altered)!;
    expect(row.sublist(58, 62), [7, 3, 18, 42]);
    expect(row[290], 23);
  });
}
