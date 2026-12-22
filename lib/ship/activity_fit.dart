import 'package:edna/codex/coriolis_catalogue.dart' show coriolisModules;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/galactic_centre.dart' show colonia, sol;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/l10n/tr.dart';
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/powerplay/powerplay_tracker.dart' show SystemPolitics;
import 'package:edna/ship/activity_model.dart';
import 'package:edna/ship/module_catalogue.dart' show fdevModules;
import 'package:edna/ship/ship_fuel.dart' show estimateJumpRanges;
import 'package:edna/ship/ship_model.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show rootBundle;

/// The bundled model, `null` until [loadActivityModel] has read it.
final activityModel = ValueNotifier<ActivityModel?>(null);
Future<void>? _loading;

Future<void> loadActivityModel() => _loading ??= () async {
  try {
    activityModel.value = ActivityModel.fromJson(
      await rootBundle.loadString('assets/activities-model.json'),
    );
  } on Object catch (error, stack) {
    app.log('Activity model unavailable', error: error, stackTrace: stack);
  }
}();

final _mount = RegExp(r'_(small|medium|large|huge)(?:_|$)');
final _size = RegExp(r'_size(\d)');
final _class = RegExp(r'_class(\d)');

/// What the activity model looks at. `null` without a list of modules, as
/// after changing ships until the game writes the new loadout.
Map<String, double>? loadoutMeasures(final ShipLoadout? ship) {
  if (ship == null || ship.modules.isEmpty) return null;
  final found = <String, double>{
    for (final m in const [
      'miningLasers', 'seismic', 'displacement', 'abrasion', 'pwa', //
      'refinery', 'prospectors', 'collectors', 'surfaceScanner', 'srv',
      'fieldRepair', 'heatSinks', 'scoop', 'shield', 'defence', 'weapons',
      'warrantScanner', 'distributor', 'thrusters',
    ])
      m: 0,
  };
  void add(final String measure, [final double amount = 1]) =>
      found[measure] = found[measure]! + amount;

  for (final module in ship.modules) {
    final item = module.item.toLowerCase();
    bool isA(final String prefix) => item.startsWith(prefix);
    int number(final RegExp r) =>
        int.tryParse(r.firstMatch(item)?[1] ?? '') ?? 0;
    final mount = switch (_mount.firstMatch(item)?[1]) {
      'small' => 1.0,
      'medium' => 2.0,
      'large' => 3.0,
      'huge' => 4.0,
      _ => 0.0,
    };
    // Rated E to A: 0 to 1.
    double rating() => ((number(_class) - 1) / 4).clamp(0, 1).toDouble();
    if (isA('hpt_mininglaser') || isA('hpt_miningtoolv2')) {
      add('miningLasers', mount);
    } else if (isA('hpt_mining_seismchrgwarhd')) {
      add('seismic');
    } else if (isA('hpt_mining_subsurfdispmisle') ||
        isA('hpt_human_extraction')) {
      add('displacement');
    } else if (isA('hpt_mining_abrblstr')) {
      add('abrasion');
    } else if (isA('hpt_mrascanner')) {
      add('pwa');
    } else if (isA('hpt_crimescanner')) {
      add('warrantScanner');
    } else if (isA('hpt_heatsinklauncher')) {
      add('heatSinks');
    } else if (isA('hpt_shieldbooster')) {
      add('defence');
    } else if (isA('hpt_')) {
      // What fits a utility mount has no size of a hardpoint.
      add('weapons', mount);
    } else if (isA('int_refinery')) {
      add('refinery');
    } else if (isA('int_dronecontrol_prospector')) {
      add('prospectors');
    } else if (isA('int_dronecontrol_collection')) {
      // One limpet more at a time with every size: 1, 3, 5 and 7.
      add('collectors', (number(_size) + 1) / 2);
    } else if (isA('int_multidronecontrol_miningv2')) {
      // Fourteen limpets at once, of both kinds.
      add('prospectors');
      add('collectors', 13);
    } else if (isA('int_multidronecontrol_mining')) {
      // Four of both kinds.
      add('prospectors');
      add('collectors', 3);
    } else if (isA('int_multidronecontrol_universal')) {
      // Eight of any kind.
      add('prospectors');
      add('collectors', 7);
    } else if (isA('int_detailedsurfacescanner')) {
      add('surfaceScanner');
    } else if (isA('int_buggybay') || isA('int_mkiilargebuggybay')) {
      add('srv');
    } else if (isA('int_repairer')) {
      add('fieldRepair');
    } else if (isA('int_shieldgenerator')) {
      add('shield');
    } else if (isA('int_shieldcellbank') || item.contains('reinforcement')) {
      add('defence');
    } else if (isA('int_guardianpowerdistributor')) {
      add('distributor');
    } else if (isA('int_powerdistributor')) {
      add('distributor', rating());
    } else if (isA('int_engine') || isA('int_mkiiagileboost_engine')) {
      add('thrusters', rating());
    } else if (isA('int_fuelscoop')) {
      final tank = ship.fuelMain;
      final info = fdevModules[item];
      final rate = coriolisModules['Fuel Scoop']
          ?.where((v) => v.size == info?.$1 && v.rating == info?.$2)
          .firstOrNull
          ?.stats['rate'];
      // The share of the main tank scooped in a minute, from kg/s and tons.
      add(
        'scoop',
        rate == null || tank == null || tank <= 0 ? 1 : rate * 60 / 1000 / tank,
      );
    }
  }
  final ranges = estimateJumpRanges(ship);
  return {
    ...found,
    'cargo': ?ship.cargoCapacity?.toDouble(),
    'jumpRange': ?(ranges.unladen ?? ranges.maximum),
    'ladenRange': ?(ranges.laden ?? ranges.maximum),
  };
}

String _styleLabel(final String style) => switch (style) {
  'laser' => tr('Laser mining'),
  'core' => tr('Deep core mining'),
  'subsurface' => tr('Sub-surface mining'),
  'surface' => tr('Surface deposit mining'),
  'hauling' => tr('Hauling'),
  'combat' => tr('Combat'),
  _ => style,
};

String? _hint(final ActivityGap gap) => switch (gap.measure) {
  'miningLasers' =>
    gap.missing
        ? tr('Fit mining lasers')
        : tr('Fit more or larger mining lasers: three of size 2 are plenty'),
  'seismic' => tr('Fit a seismic charge launcher'),
  'displacement' => tr('Fit a sub-surface displacement missile'),
  'abrasion' => tr('Fit an abrasion blaster'),
  'pwa' => tr('Fit a pulse wave analyser'),
  'refinery' => tr('Fit a refinery'),
  'prospectors' => tr('Fit a prospector limpet controller'),
  'collectors' =>
    gap.missing
        ? tr('Fit a collector limpet controller')
        : tr('Fit more or larger collector limpet controllers'),
  'surfaceScanner' => tr('Fit a detailed surface scanner'),
  'srv' => tr('Fit a planetary vehicle hangar'),
  'fieldRepair' => tr('Fit an auto field-maintenance unit'),
  'heatSinks' => tr('Fit a heat sink launcher'),
  'scoop' =>
    gap.missing ? tr('Fit a fuel scoop') : tr('Fit a faster fuel scoop'),
  'shield' => tr('Fit a shield generator'),
  'defence' => tr(
    'Fit more shield boosters, shield cell banks or reinforcements',
  ),
  'weapons' =>
    gap.missing ? tr('Fit weapons') : tr('Fit more or larger weapons'),
  'warrantScanner' => tr('Fit a kill warrant scanner'),
  'distributor' => tr('Fit a better rated power distributor'),
  'thrusters' => tr('Fit better rated thrusters'),
  'cargo' =>
    gap.missing ? tr('Fit cargo racks') : tr('Make room for more cargo'),
  'jumpRange' || 'ladenRange' => tr(
    'Extend the jump range: a better or engineered FSD, less mass',
  ),
  _ => null,
};

/// How well a loadout suits an activity, in words. [score] is that of the
/// best of the [styles], which are listed only if there are several.
typedef ActivityFit = ({
  double score,
  List<(String label, double score)> styles,
  String hintsFor,
  List<String> hints,
});

/// How well [ship] suits [activity] and what would help; `null` while the
/// ship, its modules or the [model] are not known.
ActivityFit? activityFit(
  final ActivityModel? model,
  final PilotActivity activity,
  final ShipLoadout? ship,
) {
  final measures = loadoutMeasures(ship);
  if (model == null || measures == null) return null;
  final fits = model.rate(activity.name, measures);
  if (fits.isEmpty) return null;
  final best = fits.first;
  final several = fits.length > 1;
  return (
    score: best.score,
    styles: [
      if (several)
        for (final fit in fits) (_styleLabel(fit.style), fit.score),
    ],
    hintsFor: several
        ? tr('To improve ({style}):', {'style': _styleLabel(best.style)})
        : tr('To improve:'),
    hints: best.gaps.map(_hint).nonNulls.take(3).toList(),
  );
}

/// How well the place of the ship suits an activity: how far, in ly and in
/// jumps, it is to the nearest [place] for it; 0 where the ship is in one.
typedef ActivityLocation = ({
  double score,
  String place,
  double distance,
  int jumps,
});

/// How far inhabited space reaches around Sol and Colonia, in ly. Colonisation
/// left no sharp edge, see doc/activity-suitability.md.
const _bubbleRadius = 500.0, _coloniaRadius = 50.0;

/// How well [system], where the ship is, suits [activity]. `null` if the
/// activity can be followed anywhere, or while something is not known.
/// [politics] is that of the last system reported.
ActivityLocation? activityLocation(
  final ActivityModel? model,
  final PilotActivity activity,
  final ShipLoadout? ship,
  final GalaxySystem? system,
  final SystemPolitics? politics,
) {
  final factor = model?.locations[activity.name];
  if (factor == null || ship == null || system == null) return null;
  final ranges = estimateJumpRanges(ship);
  final range = ranges.unladen ?? ranges.maximum;
  if (range == null || range <= 0) return null;

  // The powers hold no system around Colonia.
  final powerplay = activity == PilotActivity.powerplay;
  var place = tr('the Bubble');
  var distance = system.distanceTo(sol) - _bubbleRadius;
  final toColonia = system.distanceTo(colonia) - _coloniaRadius;
  if (!powerplay && toColonia < distance) {
    place = colonia.name;
    distance = toColonia;
  }
  final here = politics != null && politics.system == system.name;
  if (distance < 0 ||
      here &&
          (powerplay
              ? politics.powers.isNotEmpty
              : politics.factions.isNotEmpty)) {
    distance = 0;
  }
  final jumps = (distance / range).ceil();
  return (
    score: factor.kept(jumps.toDouble()),
    place: place,
    distance: distance,
    jumps: jumps,
  );
}
