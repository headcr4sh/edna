import 'dart:io';

import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/l10n/tr.dart' show TrLocale;
import 'package:edna/pilot_activity.dart';
import 'package:edna/powerplay/powerplay_tracker.dart';
import 'package:edna/ship/activity_fit.dart';
import 'package:edna/ship/activity_model.dart';
import 'package:edna/ship/ship_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/train_activity_model.dart' show trainActivityModel;

ShipLoadout _ship(
  final List<String> items, {
  final int cargo = 0,
  final double range = 20,
}) => ShipLoadout(
  ship: 'python',
  maxJumpRange: range,
  fuelMain: 32,
  cargoCapacity: cargo,
  modules: [
    for (final (i, item) in items.indexed) ShipModule(slot: '$i', item: item),
  ],
);

const _core = [
  'int_engine_size6_class5',
  'int_powerdistributor_size7_class5',
  'int_shieldgenerator_size5_class5',
];
const _miner = [
  ..._core,
  'int_refinery_size4_class5',
  'int_dronecontrol_prospector_size1_class5',
  'int_dronecontrol_collection_size7_class5',
  'int_dronecontrol_collection_size3_class5',
  'int_detailedsurfacescanner_tiny',
];

void main() {
  tearDown(() => TrLocale.language = null);
  final asset = File('assets/activities-model.json').readAsStringSync();
  final model = ActivityModel.fromJson(asset);
  List<StyleFit> rate(final PilotActivity activity, final ShipLoadout ship) =>
      model.rate(activity.name, loadoutMeasures(ship)!);

  test('the asset is what its examples train', () {
    final examples = File('tool/activity_examples.json').readAsStringSync();
    expect(trainActivityModel(examples), asset);
  });

  test('every activity is known, and any ship can cruise', () {
    for (final activity in PilotActivity.values) {
      expect(rate(activity, _ship(_core)), isNotEmpty, reason: activity.name);
    }
    expect(rate(PilotActivity.cruising, _ship(['x'])).single.score, 1);
  });

  test('the tools decide the kind of mining', () {
    String best(final List<String> tools) => rate(
      PilotActivity.mining,
      _ship([..._miner, ...tools], cargo: 192),
    ).where((f) => f.score > .7).map((f) => f.style).join(' ');
    const laser = 'hpt_mininglaser_fixed_medium';
    const pwa = 'hpt_mrascanner_size0_class5';
    expect(best([laser, laser, laser]), 'laser');
    expect(best(['hpt_mining_seismchrgwarhd_turret_medium', pwa]), 'core');
    expect(best(['hpt_mining_subsurfdispmisle_fixed_medium']), 'subsurface');
    expect(best(['hpt_mining_abrblstr_fixed_small']), 'surface');
    expect(best(['hpt_multicannon_fixed_huge']), '');
  });

  test('nothing makes up for a missing refinery', () {
    final fit = rate(
      PilotActivity.mining,
      _ship([
        ..._miner.where((m) => !m.contains('refinery')),
        for (var i = 0; i < 3; i++) 'hpt_mininglaser_fixed_medium',
      ], cargo: 192),
    ).first;
    expect(fit.score, lessThan(.05));
    expect(fit.gaps.first, (
      measure: 'refinery',
      missing: true,
      loss: fit.gaps.first.loss,
    ));
  });

  test('explorers want range and a fuel scoop, haulers want room', () {
    double score(final PilotActivity a, final ShipLoadout s) =>
        rate(a, s).first.score;
    final explorer = _ship([
      ..._core,
      'int_fuelscoop_size6_class5',
      'int_detailedsurfacescanner_tiny',
    ], range: 60);
    final hauler = _ship(_core, cargo: 280);
    expect(score(PilotActivity.exploration, explorer), greaterThan(.7));
    expect(score(PilotActivity.exploration, hauler), lessThan(.1));
    expect(score(PilotActivity.trading, hauler), greaterThan(.7));
    expect(score(PilotActivity.trading, explorer), lessThan(.1));
  });

  test('mining tools are no weapons, utilities neither', () {
    final measures = loadoutMeasures(
      _ship([
        'hpt_mininglaser_fixed_medium',
        'hpt_crimescanner_size0_class5',
        'hpt_multicannon_gimbal_large',
      ]),
    )!;
    expect(measures['weapons'], 3);
    expect(measures['miningLasers'], 2);
    expect(measures['warrantScanner'], 1);
  });

  group('the location', () {
    ActivityLocation? at(
      final PilotActivity activity,
      final double x,
      final double z, {
      final double range = 20,
      final SystemPolitics? politics,
    }) => activityLocation(
      model,
      activity,
      _ship(_core, range: range),
      GalaxySystem(name: 'Here', x: x, y: 0, z: z),
      politics,
    );

    test('matters only where others are needed', () {
      for (final a in [PilotActivity.cruising, PilotActivity.exploration]) {
        expect(at(a, 0, 60000), isNull);
      }
      expect(at(PilotActivity.powerplay, 0, 60000)!.score, lessThan(.05));
      expect(at(PilotActivity.trading, 0, 60000)!.score, lessThan(.1));
      expect(at(PilotActivity.hunting, 0, 60000)!.score, lessThan(.1));
      expect(at(PilotActivity.mining, 0, 60000)!.score, closeTo(.6, .05));
      for (final a in PilotActivity.values) {
        expect(at(a, 100, 0)?.score ?? 1, 1);
      }
    });

    test('counts by the jump range', () {
      final hauler = at(PilotActivity.trading, 1000, 0, range: 15)!;
      final explorer = at(PilotActivity.trading, 1000, 0, range: 75)!;
      expect(hauler.distance, 500);
      expect(explorer.distance, 500);
      expect(explorer.jumps, lessThan(hauler.jumps));
      expect(explorer.score, greaterThan(hauler.score + .2));
    });

    test('Colonia is inhabited, but without powers', () {
      final trading = at(PilotActivity.trading, -9530, 19300)!;
      expect(trading.place, 'Colonia');
      expect(trading.distance, lessThan(1100));
      final powerplay = at(PilotActivity.powerplay, -9530, 19808)!;
      expect(powerplay.place, 'the Bubble');
      expect(powerplay.score, lessThan(.05));
    });

    test('a colony far out is inhabited, if the ship is in it', () {
      SystemPolitics politics(final String system) => SystemPolitics(
        system: system,
        at: DateTime.utc(2026),
        factions: const [SystemFaction(name: 'Settlers', influence: 1)],
      );
      double score(final PilotActivity a, final String system) =>
          at(a, 0, 60000, politics: politics(system))!.score;
      expect(score(PilotActivity.trading, 'Here'), 1);
      expect(score(PilotActivity.trading, 'Elsewhere'), lessThan(.1));
      expect(score(PilotActivity.powerplay, 'Here'), lessThan(.05));
    });
  });

  test('several styles are listed, with hints for the best', () {
    final ship = _ship([..._miner, 'hpt_mininglaser_fixed_medium'], cargo: 192);
    final fit = activityFit(model, PilotActivity.mining, ship)!;
    expect(fit.styles.first, ('Laser mining', fit.score));
    expect(fit.styles, hasLength(4));
    expect(fit.hintsFor, 'To improve (Laser mining):');
    expect(fit.hints.single, startsWith('Fit more or larger mining lasers'));
    final cruising = activityFit(model, PilotActivity.cruising, ship)!;
    expect(cruising.score, 1);
    expect([...cruising.styles, ...cruising.hints], isEmpty);
    expect(activityFit(null, PilotActivity.mining, ship), isNull);
    expect(
      activityFit(
        model,
        PilotActivity.mining,
        const ShipLoadout(ship: 'python'),
      ),
      isNull,
    );
  });
}
