import 'dart:io';

import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late File journal;
  late VisitedSystems db;

  const outpost = PlannedFacility(
    id: 0,
    parentId: 0,
    name: 'Planned Commercial',
    type: 'Outpost',
    subtype: 'Commercial',
    layout: 'Plutus',
  );
  const system = '"StarSystem":"Kuang","SystemAddress":42';
  Future<ColonyPlan> plan([Map<String, Object?> params = const {}]) =>
      db.colonyPlan('F1', 42, params);

  Future<ColonyPlan> action(
    ColonyPlan current,
    String op, {
    int? id,
    String? name,
  }) => plan({
    'blueprint': op,
    'revision': current.revision,
    'id': ?id,
    'name': ?name,
    if (op == 'load') 'token': current.preview!.token,
  });

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('edna_blueprints');
    db = VisitedSystems(file: () => File('${directory.path}/galaxy.db'));
    journal = File('${directory.path}/Journal.2026-12-01T100000.01.log')
      ..writeAsStringSync(
        '{"timestamp":"2026-12-01T10:00:00Z","event":"Commander","FID":"F1","Name":"Cmdr F1"}\n'
        '{"timestamp":"2026-12-01T10:01:00Z","event":"Scan",$system,"BodyID":0,"BodyName":"Kuang","StarType":"G"}\n'
        '{"timestamp":"2026-12-01T10:02:00Z","event":"ColonisationSystemClaim",$system}\n',
      );
    await db.importJournals(directory);
  });

  tearDown(() async {
    await db.close();
    directory.deleteSync(recursive: true);
  });

  test(
    'saved targets survive edits, restart, reset and journal replay',
    () async {
      expect((await plan()).dirty, isFalse);
      final working = await plan({'facility': outpost.toJson()});
      expect(working.dirty, isTrue);
      final saved = await action(working, 'save', name: 'Commerce');
      final id = saved.savedPlans.single.id;
      expect(saved.activeId, id);
      expect(saved.dirty, isFalse);
      final renamed = await action(saved, 'rename', id: id, name: 'Trade');
      expect(renamed.savedPlans.single.name, 'Trade');
      expect(renamed.dirty, isFalse);
      await plan({'delete': working.facilities.single.id});
      await db.close();
      final edited = await plan();
      expect(edited.activeId, id);
      expect(edited.dirty, isTrue);
      await expectLater(action(renamed, 'reset'), throwsStateError);
      await expectLater(action(renamed, 'save', id: id), throwsStateError);
      final reset = await action(edited, 'reset');
      expect(reset.activeId, isNull);
      expect(reset.dirty, isFalse);
      await db.readJournalsAgain(directory, onBytes: (_) {});
      final restored = await plan();
      expect(restored.savedPlans.single.id, id);
      expect(restored.savedPlans.single.name, 'Trade');
      final preview = await action(restored, 'preview', id: id);
      expect(preview.preview!.builds, 1);
      await expectLater(
        plan({
          'blueprint': 'load',
          'id': id,
          'revision': preview.revision,
          'token': 'invalid',
        }),
        throwsStateError,
      );
      expect((await plan()).facilities, isEmpty);
      final loaded = await action(
        ColonyPlan.fromJson(preview.toJson()),
        'load',
        id: id,
      );
      expect(loaded.dirty, isFalse);
      expect(loaded.activeId, id);
      expect(loaded.facilities.single.name, outpost.name);
      expect(loaded.facilities.single.plan.toJson(), outpost.plan.toJson());
      final changed = await plan({
        'facility': {...loaded.facilities.single.toJson(), 'name': 'New name'},
      });
      final updated = await action(changed, 'save', id: id);
      expect(updated.dirty, isFalse);
      expect(updated.savedPlans.single.id, id);
      final copy = await action(updated, 'save', name: 'Copy');
      expect(copy.activeId, isNot(id));
      final removed = await action(copy, 'delete', id: id);
      expect(removed.savedPlans.single.name, 'Copy');
      expect(removed.facilities.single.name, 'New name');
    },
  );

  test(
    'undoing work restores the clean state even with new local IDs',
    () async {
      final working = await plan({'facility': outpost.toJson()});
      final saved = await action(working, 'save', name: 'Trade');
      final removed = await plan({'delete': working.facilities.single.id});
      expect(removed.dirty, isTrue);
      final restored = await plan({'facility': outpost.toJson()});
      expect(restored.dirty, isFalse);
      expect(restored.activeId, saved.activeId);
      final deleted = await action(restored, 'delete', id: saved.activeId);
      expect(deleted.dirty, isTrue);
      expect(deleted.facilities.single.name, outpost.name);
      expect(deleted.activeId, isNull);
    },
  );

  test('a valid plan ID cannot escape its system or commander', () async {
    final working = await plan({'facility': outpost.toJson()});
    final saved = await action(working, 'save', name: 'Original');
    final id = saved.savedPlans.single.id;
    for (final (fid, address) in [('F1', 43), ('F2', 42)]) {
      await db.colonisation(fid, claim: (address: address, claimed: true));
      final other = await db.colonyPlan(fid, address, {});
      expect(other.savedPlans, isEmpty);
      expect(other.activeId, isNull);
      for (final op in ['preview', 'rename', 'delete']) {
        await expectLater(
          db.colonyPlan(fid, address, {
            'blueprint': op,
            'revision': other.revision,
            'id': id,
            if (op == 'rename') 'name': 'Foreign',
          }),
          throwsStateError,
        );
      }
    }
    await db.colonisation('F1', claim: (address: 42, claimed: true));
    expect((await plan()).savedPlans.single.name, 'Original');
  });

  test(
    'load rebuilds a vanished port, keeps a renamed equivalent and marks additions for demolition',
    () async {
      Future<void> dock(
        int market,
        String name,
        String subtype,
        String layout,
      ) async {
        journal.writeAsStringSync(
          '{"timestamp":"2026-12-01T10:03:${market}Z","event":"Docked",$system,'
          '"MarketID":$market,"StationName":"$name","StationType":"Outpost"}\n',
          mode: FileMode.append,
        );
        await db.importJournals(directory);
        expect(
          await db.editFacility('F1', market, {
            'parentId': 0,
            'subtype': subtype,
            'layout': layout,
          }),
          isTrue,
        );
      }

      await dock(10, 'Original Industrial', 'Industrial', 'Vulcan');
      final working = await plan({'facility': outpost.toJson()});
      final saved = await action(working, 'save', name: 'Two ports');
      final id = saved.activeId!;
      await action(saved, 'reset');
      await db.editStation(10, null);
      await dock(11, 'Built Commercial', 'Commercial', 'Plutus');
      final stale = await action(await plan(), 'preview', id: id);
      await dock(12, 'Surplus', 'Pirate', 'Dysnomia');
      await expectLater(action(stale, 'load', id: id), throwsStateError);
      expect((await plan()).demolitions, isEmpty);
      final preview = await action(await plan(), 'preview', id: id);
      expect(preview.preview!.stations, 1);
      expect(preview.preview!.builds, 1);
      expect(preview.preview!.demolitions, 1);
      expect(preview.preview!.conflicts, isEmpty);
      final loaded = await action(preview, 'load', id: id);
      expect(loaded.demolitions, {12});
      expect(loaded.facilities.single.name, 'Original Industrial');
      expect(loaded.facilities.single.layout, 'Vulcan');
      expect(loaded.facilities.single.parentId, 0);
      expect(
        (await db.scans(42, 'F1')).stations.map((s) => s.marketId),
        unorderedEquals([11, 12]),
      );
      expect((await db.colonisation('F1'))!.demolitions, {12});
    },
  );

  test('reset and load preserve corrected slots and paused real sites', () async {
    journal.writeAsStringSync(
      '{"timestamp":"2026-12-01T10:03:00Z","event":"Docked",$system,"MarketID":7,'
      '"StationName":"Orbital Construction Site: Relay One","StationType":"SpaceConstructionDepot"}\n'
      '{"timestamp":"2026-12-01T10:04:00Z","event":"ColonisationConstructionDepot","MarketID":7}\n',
      mode: FileMode.append,
    );
    await db.importJournals(directory);
    const relay = FacilityData(
      parentId: 0,
      type: 'Installation',
      subtype: 'Relay',
      layout: 'Enodia',
    );
    await db.colonisation('F1', edit: (t) => t.edit(7, relay));
    await db.colonisation('F1', edit: (t) => t.setEnabled(7, false));
    final retained = await action(await plan(), 'save', name: 'With relay');
    final pending = await plan({'demolition': 7, 'planned': true});
    expect(pending.dirty, isTrue);
    final saved = await action(pending, 'save', name: 'Without relay');
    final slots = await plan({
      'slots': {'bodyId': 0, 'orbit': 4, 'surface': 0},
    });
    final reset = await action(slots, 'reset');
    expect(reset.demolitions, isEmpty);
    expect(reset.savedPlans, hasLength(2));
    final preview = await action(reset, 'preview', id: saved.activeId);
    final loaded = await action(preview, 'load', id: saved.activeId);
    expect(loaded.demolitions, {7});
    expect(loaded.slots[0]!.orbit, 4);
    final withRelay = await action(loaded, 'preview', id: retained.activeId);
    expect(withRelay.preview!.sites, 1);
    final restored = await action(withRelay, 'load', id: retained.activeId);
    expect(restored.demolitions, isEmpty);
    final site = (await db.colonisation('F1'))!.depots.single;
    expect(site.paused, isTrue);
    expect(site.plan.toJson(), relay.toJson());
  });
}
