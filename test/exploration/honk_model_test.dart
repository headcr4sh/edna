import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/honk_tracker.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart';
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
      expect(
        scores.keys,
        unorderedEquals(['elw', 'terraformable', 'water', 'ammonia']),
      );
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
    'the session publishes a honk estimate and retires it at FSS completion',
    () async {
      final fixture = fixtures.first;
      final honk = fixture['honk'] as Map<String, dynamic>;
      final scans = (fixture['scans'] as List).cast<Map<String, dynamic>>();
      final address = honk['SystemAddress'] as int;
      final session = SessionStorage();
      final source = _Journal();
      final previous = SessionStorage.gameProcessCheck;
      SessionStorage.gameProcessCheck = () async => true;
      final published = Completer<void>();
      final cleared = Completer<void>();
      void observe() {
        if (session.bodyPrediction != null && !published.isCompleted) {
          published.complete();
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
        SessionStorage.gameProcessCheck = previous;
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
      for (final star in scans) {
        source.add(star);
      }
      source.add(honk);

      await published.future.timeout(const Duration(seconds: 5));
      final encoded = StateSections.instance.produceAll()['bodyPrediction'];
      expect(encoded, model.predict(honk: honk, scans: scans)!.toJson());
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
}
