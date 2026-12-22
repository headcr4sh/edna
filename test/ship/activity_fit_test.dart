import 'dart:io';

import 'package:edna/l10n/tr.dart' show TrLocale;
import 'package:edna/pilot_activity.dart';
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
