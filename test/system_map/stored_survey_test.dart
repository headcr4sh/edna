import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_map_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Source extends PlayerJournalEventRecordSource {
  final controller = StreamController<PlayerJournalEventRecord>.broadcast();

  @override
  Stream<PlayerJournalEventRecord> stream() => controller.stream;

  void send(Map<String, dynamic> json, {bool end = false}) {
    controller.add(
      PlayerJournalEventRecord.fromJson({
        'timestamp': '2026-12-10T00:00:00Z',
        ...json,
      })..endsReplay = end,
    );
  }
}

class _Api extends EdsmApi {
  int calls = 0;
  @override
  Future<EdsmBodies> bodies(String systemName) async {
    calls++;
    return const EdsmBodies(
      EdsmStatus.ok,
      [
        SystemBody(
          id: 1,
          name: 'Home 1',
          kind: BodyKind.planet,
          knownToEdsm: true,
          radiusKm: 123,
          earthMasses: 22,
        ),
        SystemBody(
          id: 2,
          name: 'Home 2',
          kind: BodyKind.planet,
          knownToEdsm: true,
        ),
      ],
      2,
      42,
    );
  }
}

class _DelayedApi extends EdsmApi {
  final requests = <String>[];
  final reply = Completer<EdsmBodies>();

  @override
  Future<EdsmBodies> bodies(String name) async {
    requests.add(name);
    if (name == 'Home') return reply.future;
    return const EdsmBodies(EdsmStatus.notKnown);
  }
}

const _jump = {
  'event': 'StartJump',
  'JumpType': 'Hyperspace',
  'StarSystem': 'Home',
  'SystemAddress': 42,
};
const _arrival = {
  'event': 'FSDJump',
  'StarSystem': 'Home',
  'SystemAddress': 42,
  'StarPos': [1.0, 2.0, 3.0],
};
const _commander = {'event': 'Commander', 'Name': 'One', 'FID': 'F1'};
const _scan = {
  'event': 'Scan',
  'BodyID': 1,
  'BodyName': 'Home 1',
  'ScanType': 'Detailed',
  'PlanetClass': 'High metal content body',
  'MassEM': 1.0,
  'SurfaceGravity': 3.0,
  'SurfaceTemperature': 180.0,
  'AtmosphereType': 'Oxygen',
  'Landable': true,
  'WasDiscovered': false,
  'WasMapped': false,
  'WasFootfalled': false,
};
const _signals = {
  'event': 'FSSBodySignals',
  'BodyID': 1,
  'BodyName': 'Home 1',
  'Signals': [
    {'Type': r'$SAA_SignalType_Biological;', 'Count': 2},
  ],
};
const _organic = {
  'event': 'ScanOrganic',
  'Body': 1,
  'Genus': r'$Codex_Ent_Stratum_Genus_Name;',
  'Species': r'$Codex_Ent_Stratum_07_Name;',
  'Variant': r'$Codex_Ent_Stratum_07_K_Name;',
  'ScanType': 'Analyse',
};

Future<void> _until(SessionStorage session, bool Function() condition) async {
  if (condition()) return;
  final done = Completer<void>();
  void changed() {
    if (!done.isCompleted && condition()) done.complete();
  }

  session.addListener(changed);
  try {
    await done.future.timeout(const Duration(seconds: 5));
  } finally {
    session.removeListener(changed);
  }
}

void main() {
  test(
    'a carrier ride gets its distance from the local system address before EDSM responds',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna-carrier');
      final store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
      final session = SessionStorage()..clear();
      final source = _Source();
      final api = _DelayedApi();
      final service = SystemMapService(visited: store, api: api);
      addTearDown(() async {
        service.stop();
        session.clear();
        await source.controller.close();
        await store.close();
        dir.deleteSync(recursive: true);
      });
      await store.upsertSystems(const [
        GalaxySystem(address: 42, name: 'Previous name', x: 301, y: 402, z: 3),
        GalaxySystem(address: 45, name: 'Home', x: 15, y: 12, z: 3),
      ]);
      session.listenTo(source);
      service.start(session);
      source.send(_commander);
      source.send({..._arrival, 'StarSystem': 'Away', 'SystemAddress': 7});
      source.send({
        'event': 'Docked',
        'MarketID': 34,
        'StationType': 'FleetCarrier',
      }, end: true);
      await _until(
        session,
        () => session.systemMap?.edsm == EdsmStatus.notKnown,
      );
      source.send({
        'event': 'CarrierJumpRequest',
        'CarrierID': 34,
        'SystemName': 'Home',
        'SystemAddress': 42,
        'DepartureTime': '2026-12-10T00:16:00Z',
      });
      source.send({
        'event': 'CarrierLocation',
        'CarrierID': 34,
        'StarSystem': 'Home',
        'SystemAddress': 42,
        'timestamp': '2026-12-10T00:15:58Z',
      });
      await _until(
        session,
        () => session.jumpExploration?.catalogueDistanceLy != null,
      );
      expect(session.jumpExploration!.catalogueDistanceLy, 500);
      expect(session.hyperspaceJump!.origin, 'Away');
      expect(session.hyperspaceJump!.carrier, isNotNull);
      api.reply.complete(const EdsmBodies(EdsmStatus.notKnown));
      await _until(
        session,
        () => session.jumpExploration?.edsm == EdsmStatus.notKnown,
      );
      expect(session.jumpExploration!.catalogueDistanceLy, 500);
      expect(api.requests, ['Away', 'Home']);
    },
  );

  test('a cancelled destination cannot overwrite a subsequent jump', () async {
    final session = SessionStorage()..clear();
    final source = _Source();
    final api = _DelayedApi();
    final service = SystemMapService(api: api);
    addTearDown(() async {
      service.stop();
      session.clear();
      await source.controller.close();
    });
    session.listenTo(source);
    service.start(session);
    source.send(_commander);
    source.send({
      ..._arrival,
      'StarSystem': 'Away',
      'SystemAddress': 7,
    }, end: true);
    await _until(session, () => session.systemMap?.edsm == EdsmStatus.notKnown);
    source.send(_jump);
    await _until(
      session,
      () => session.jumpExploration?.historyAvailable == false,
    );
    source.send({'event': 'SupercruiseExit'});
    await _until(session, () => session.hyperspaceJump == null);
    source.send({..._jump, 'StarSystem': 'Other', 'SystemAddress': 4});
    await _until(
      session,
      () => session.jumpExploration?.edsm == EdsmStatus.notKnown,
    );
    api.reply.complete(const EdsmBodies(EdsmStatus.ok, [], 52, 42));
    await Future<void>.delayed(Duration.zero);
    expect(session.hyperspaceJump?.destination, 'Other');
    expect(session.jumpExploration?.edsm, EdsmStatus.notKnown);
    expect(session.jumpExploration?.total, isNull);
  });

  test(
    'the jump preview relays a Frontier visit without fabricating a date',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna-destination');
      final store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
      final session = SessionStorage()..clear();
      final source = _Source();
      final service = SystemMapService(visited: store, api: _Api());
      addTearDown(() async {
        service.stop();
        session.clear();
        await source.controller.close();
        await store.close();
        dir.deleteSync(recursive: true);
      });
      await store.storeFrontierVisits('F1', [42], DateTime.utc(2026, 12, 9));
      session.listenTo(source);
      service.start(session);
      source.send(_commander);
      source.send({
        ..._arrival,
        'StarSystem': 'Away',
        'SystemAddress': 7,
      }, end: true);
      source.send(_jump);
      await _until(
        session,
        () => session.jumpExploration?.historyAvailable == true,
      );
      final preview = session.jumpExploration!;
      expect(preview.lastVisit, isNull);
      expect(preview.frontierVisit, isTrue);
      final received = JumpExploration.tryFromJson(preview.toJson())!;
      expect(received.frontierVisit, isTrue);
      expect(received.lastVisit, isNull);
    },
  );

  for (final earlyArrival in [false, true]) {
    test(
      'jump preview is isolated and shares the EDSM request, early arrival: $earlyArrival',
      () async {
        final dir = Directory.systemTemp.createTempSync('edna-destination');
        final store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
        final session = SessionStorage()..clear();
        final source = _Source();
        final api = _DelayedApi();
        final service = SystemMapService(visited: store, api: api);
        addTearDown(() async {
          service.stop();
          session.clear();
          await source.controller.close();
          await store.close();
          dir.deleteSync(recursive: true);
        });
        final log = File('${dir.path}/Journal.2026-12-09T000000.01.log');
        log.writeAsStringSync(
          [
                _commander,
                _arrival,
                {'event': 'FSSDiscoveryScan', 'BodyCount': 3, 'Progress': .5},
                _scan,
                _signals,
                {'event': 'SAAScanComplete', 'BodyID': 1},
                _organic,
                {
                  'event': 'CodexEntry',
                  'BodyID': 1,
                  'Name': _organic['Variant'],
                  'EntryID': 2420702,
                },
              ]
              .map(
                (e) =>
                    '${jsonEncode({'timestamp': '2026-12-09T00:00:00Z', ...e})}\n',
              )
              .join(),
        );
        await store.importJournals(dir);
        session.listenTo(source);
        service.start(session);
        source.send(_commander);
        source.send({
          ..._arrival,
          'StarSystem': 'Away',
          'SystemAddress': 7,
        }, end: true);
        await _until(
          session,
          () => session.systemMap?.edsm == EdsmStatus.notKnown,
        );
        source.send(_jump);
        await _until(
          session,
          () => session.jumpExploration?.historyAvailable == true,
        );
        final history = session.jumpExploration!;
        expect(history.lastVisit, DateTime.utc(2026, 12, 9));
        expect(history.fssDone, isFalse);
        expect(history.scanned, 1);
        expect(history.bioLeft, 1);
        expect(history.edsm, EdsmStatus.unknown);
        expect(session.survey.system, 'Away');
        expect(session.systemMap!.name, 'Away');
        expect(api.requests, ['Away', 'Home']);
        if (earlyArrival) {
          // A second countdown begins before the first lookup has returned.
          source.send({'event': 'SupercruiseExit'});
          await _until(session, () => session.hyperspaceJump == null);
          source.send(_jump);
          await _until(
            session,
            () => session.jumpExploration?.historyAvailable == true,
          );
          source.send(_arrival);
          await _until(session, () => session.systemMap?.name == 'Home');
        }
        api.reply.complete(
          const EdsmBodies(
            EdsmStatus.ok,
            [
              SystemBody(
                id: 1,
                name: 'Home 1',
                kind: BodyKind.planet,
                subType: 'Water world',
                earthMasses: 1,
                knownToEdsm: true,
              ),
              SystemBody(
                id: 2,
                name: 'Home 2',
                kind: BodyKind.planet,
                subType: 'Ammonia world',
                earthMasses: 1,
                knownToEdsm: true,
              ),
            ],
            3,
            42,
          ),
        );
        if (!earlyArrival) {
          await _until(
            session,
            () => session.jumpExploration?.edsm == EdsmStatus.ok,
          );
          final preview = session.jumpExploration!;
          expect(preview.total, 3);
          expect(preview.listed, 2);
          expect(preview.mappingLeft, 1);
          expect(preview.bioLeft, 1);
          expect(preview.value, greaterThan(1000000));
          expect(session.systemMap!.name, 'Away');
          expect(session.survey.bodies, isEmpty);
          source.send(_arrival);
        }
        await _until(
          session,
          () =>
              session.systemMap?.edsm == EdsmStatus.ok &&
              session.survey.scanned == 1,
        );
        expect(api.requests, ['Away', 'Home']);
        expect(session.jumpExploration, isNull);
        expect(session.systemMap!.knownBodies, 2);
        expect((await store.scans(42, 'F1')).bodies, hasLength(1));
        expect(await store.lastVisit(7, 'F1'), isNull);
      },
    );
  }

  test(
    'a revisit restores personal scans and continues from new commits',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna-survey');
      final store = VisitedSystems.instance;
      final original = visitedSystemsFile;
      visitedSystemsFile = () => File('${dir.path}/galaxy.db');
      final session = SessionStorage()..clear();
      final source = _Source();
      final api = _Api();
      final service = SystemMapService(visited: store, api: api);
      addTearDown(() async {
        service.stop();
        session.clear();
        await source.controller.close();
        await store.close();
        visitedSystemsFile = original;
        dir.deleteSync(recursive: true);
      });
      final journal = File('${dir.path}/Journal.2026-12-09T000000.01.log');
      Future<void> append(List<Map<String, Object?>> events) async {
        journal.writeAsStringSync(
          events
              .map(
                (e) =>
                    '${jsonEncode({'timestamp': '2026-12-09T00:00:00Z', ...e})}\n',
              )
              .join(),
          mode: FileMode.append,
        );
        await store.importJournals(dir);
      }

      await append([
        _commander,
        _arrival,
        {'event': 'FSSDiscoveryScan', 'Progress': 1, 'BodyCount': 2},
        _signals,
        _scan,
        {
          'event': 'SAAScanComplete',
          'BodyID': 1,
          'ProbesUsed': 6,
          'EfficiencyTarget': 4,
        },
        {'event': 'SAAScanComplete', 'BodyID': 3, 'BodyName': 'Home 1 A Ring'},
        {..._scan, 'MassEM': null, 'WasMapped': true},
        _organic,
      ]);
      await store.close();
      session.listenTo(source);
      service.start(session);
      source.send(_commander);
      source.send(_arrival, end: true);
      await _until(
        session,
        () => session.survey.allFound && session.systemMap?.knownBodies == 2,
      );
      final survey = session.survey;
      final body = survey.bioTargets.single;
      expect(survey.scanned, 1);
      expect(body.mapped, isTrue);
      expect(body.wasMapped, isFalse);
      expect(body.mappingEfficient, isFalse);
      expect(body.predictedSpecies, isNotEmpty);
      expect(body.analysed, 1);
      expect(body.codexScanned, 0);
      expect(SurveyPayout.estimate(survey).scanned, greaterThan(19010800));
      final planet = session.systemMap!.bodies.firstWhere((b) => b.id == 1);
      expect(planet.radiusKm, 123);
      expect(planet.earthMasses, 1.0);
      expect(planet.wasMapped, isFalse);
      expect(planet.wasFootfalled, isFalse);
      expect(planet.rings.single.mapped, isTrue);
      expect(session.exploration.unsoldBodies, 0);
      expect(session.exploration.unsoldOrganisms, 0);

      // Querying from another client cannot select a different commander or
      // accidentally pull EDSM data into the stored snapshot.
      final result =
          await DirectFetchers().fetch(DataKind.systemScans, {
                'name': 'Home',
                'address': '42',
                'commander': 'F2',
              })
              as Map;
      final local = SystemMap.tryFromJson(result['map'])!;
      expect(local.bodies.single.scannedByPlayer, isTrue);
      expect(local.bodies.single.radiusKm, isNull);
      expect(
        SystemSurvey.tryFromJson(
          result['survey'],
        ).bioTargets.single.predictedSpecies,
        isEmpty,
      );
      expect(
        SystemSurvey.tryFromJson(result['survey']).bioTargets.single.mapped,
        isTrue,
      );

      // The survey can change while the orbital measurements stay identical.
      await append([
        {
          'event': 'CodexEntry',
          'BodyID': 1,
          'Name': _organic['Variant'],
          'EntryID': 2420702,
        },
      ]);
      await _until(
        session,
        () => session.survey.bioTargets.single.codexScanned == 1,
      );
      expect(api.calls, 1);
      final revision = session.galaxyJournalChanges.value;
      source.send({..._scan, 'MassEM': 3.0, 'WasMapped': true});
      await _until(
        session,
        () => session.galaxyJournalChanges.value != revision,
      );
      expect(session.survey.bioTargets.single.wasMapped, isFalse);
      expect(
        session.systemMap!.bodies.firstWhere((b) => b.id == 1).earthMasses,
        3.0,
      );

      // Switching FIDs in the same system keeps observations, never credit.
      source.send({'event': 'Commander', 'Name': 'Two', 'FID': 'F2'});
      source.send(_arrival);
      await _until(
        session,
        () => session.cmdr?.fid == 'F2' && session.survey.bioTargets.isNotEmpty,
      );
      final other = session.survey.bioTargets.single;
      expect(other.scanned, isFalse);
      expect(other.mapped, isFalse);
      expect(other.genuses.single.symbol, _organic['Variant']);
      expect(other.analysed, 0);
      expect(other.codexScanned, 0);
      expect(session.survey.honked, isFalse);
      expect(session.survey.allFound, isFalse);
      expect(
        session.systemMap!.bodies
            .firstWhere((b) => b.id == 1)
            .rings
            .single
            .mapped,
        isNull,
      );
    },
  );
}
