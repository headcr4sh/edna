import 'package:edna/l10n/tr.dart';

// The types of lib/encyclopedia/coriolis_catalogue.dart, which
// tool/update_coriolis.py generates from EDCD's coriolis-data: the stats of
// the game, as the Coriolis shipyard knows them.

/// A ship as it leaves the shipyard.
final class ShipSpec {
  const ShipSpec({
    required this.manufacturer,
    required this.size,
    required this.cost,
    required this.hullMass,
    required this.speed,
    required this.boost,
    required this.armour,
    required this.shields,
    required this.hardness,
    required this.masslock,
    required this.crew,
    required this.core,
    required this.hardpoints,
    required this.utility,
    required this.internals,
  });

  final String manufacturer;

  /// The landing pad it needs: 1 small, 2 medium, 3 large.
  final int size;

  /// Credits, with the default modules.
  final int cost;

  /// Tons, without modules.
  final double hullMass;

  /// m/s.
  final double speed;
  final double boost;
  final double armour;

  /// Megajoules, before the shield generator.
  final double shields;
  final double hardness;
  final int masslock;
  final int crew;

  /// The sizes of the core slots, in the order of [coreSlotNames].
  final List<int> core;

  /// The sizes of the hardpoints: 1 small to 4 huge.
  final List<int> hardpoints;

  /// How many utility mounts.
  final int utility;

  /// The optional internal slots: size, and what only may go in it
  /// (`Military`, `Cargo`, `Fighter`, `Limpets`, `PlanetaryApproachSuite`).
  final List<(int, String?)> internals;
}

/// One size, rating and mount of a module.
final class ModuleVariant {
  const ModuleVariant(
    this.size,
    this.rating,
    this.mount,
    this.group,
    this.stats,
  );
  final int size;
  final String rating;

  /// `Fixed`, `Gimballed` or `Turreted`; `null` if it is not a weapon.
  final String? mount;

  /// The group Coriolis puts it in, e.g. `fsd`.
  final String group;

  /// By key, see [moduleStatLabel].
  final Map<String, double> stats;
}

/// A blueprint of the engineers, for one kind of module.
final class Blueprint {
  const Blueprint(
    this.id,
    this.name, {
    required this.modules,
    required this.grades,
  });

  /// As the journal names it, e.g. `FSD_LongRange`.
  final String id;
  final String name;

  /// The modules it is for, by name.
  final List<String> modules;
  final List<BlueprintGrade> grades;
}

/// What a grade of a [Blueprint] does to a module, may be [good] for it,
/// in [percent] or in the unit of the stat.
typedef BlueprintEffect = (double, double, {bool percent, bool? good});

final class BlueprintGrade {
  const BlueprintGrade(
    this.grade, {
    required this.engineers,
    required this.materials,
    required this.effects,
  });
  final int grade;

  /// Who offers the grade.
  final List<String> engineers;

  /// What one roll costs: material by English name, and how many.
  final Map<String, int> materials;

  /// By stat key, see [moduleStatLabel]: the smallest and largest change.
  final Map<String, BlueprintEffect> effects;
}

final class ExperimentalEffect {
  const ExperimentalEffect(
    this.id,
    this.name,
    this.description, {
    required this.modules,
    required this.materials,
  });
  final String id;
  final String name;
  final String description;
  final List<String> modules;
  final Map<String, int> materials;
}

/// The core slots of [ShipSpec.core].
List<String> coreSlotNames() => [
  tr('Power plant'),
  tr('Thrusters'),
  tr('Frame shift drive'),
  tr('Life support'),
  tr('Power distributor'),
  tr('Sensors'),
  tr('Fuel tank'),
];

/// What may go only in a restricted optional slot.
String restrictedSlotName(final String kind) => switch (kind) {
  'Military' => tr('Military'),
  'Cargo' => tr('Cargo'),
  'Fighter' => tr('Fighter hangar'),
  'Limpets' => tr('Limpet controllers'),
  'PlanetaryApproachSuite' => tr('Planetary approach suite'),
  _ => kind,
};

/// The name and unit of a stat; the raw [key] where E.D.N.A. has no name.
(String, String) moduleStatLabel(final String key) => switch (key) {
  'mass' => (tr('Mass'), 't'),
  'power' => (tr('Power draw'), 'MW'),
  'integrity' => (tr('Integrity'), ''),
  'cost' => (tr('Price'), 'CR'),
  'pgen' => (tr('Power output'), 'MW'),
  'eff' => (tr('Heat efficiency'), ''),
  'optmass' => (tr('Optimal mass'), 't'),
  'maxfuel' => (tr('Fuel per jump'), 't'),
  'minmass' => (tr('Minimum mass'), 't'),
  'maxmass' => (tr('Maximum mass'), 't'),
  'engcap' => (tr('Engine capacity'), 'MJ'),
  'engrate' => (tr('Engine recharge'), 'MW'),
  'syscap' => (tr('System capacity'), 'MJ'),
  'sysrate' => (tr('System recharge'), 'MW'),
  'wepcap' => (tr('Weapon capacity'), 'MJ'),
  'weprate' => (tr('Weapon recharge'), 'MW'),
  'range' => (tr('Range'), 'm'),
  'time' => (tr('Time'), 's'),
  'rate' => (tr('Rate'), ''),
  'fuel' => (tr('Fuel'), 't'),
  'cargo' => (tr('Cargo'), 't'),
  'passengers' => (tr('Passengers'), ''),
  'bins' => (tr('Bins'), ''),
  'bays' => (tr('Bays'), ''),
  'shieldboost' => (tr('Shield boost'), '%'),
  'explres' => (tr('Explosive resistance'), '%'),
  'kinres' => (tr('Kinetic resistance'), '%'),
  'thermres' => (tr('Thermal resistance'), '%'),
  'hullreinforcement' => (tr('Hull reinforcement'), ''),
  'shieldreinforcement' => (tr('Shield reinforcement'), 'MJ'),
  'regen' => (tr('Regeneration'), 'MJ/s'),
  'brokenregen' => (tr('Broken regeneration'), 'MJ/s'),
  'damage' => (tr('Damage'), ''),
  'piercing' => (tr('Armour piercing'), ''),
  'falloff' => (tr('Damage falloff'), 'm'),
  'thermload' => (tr('Thermal load'), ''),
  'distdraw' => (tr('Distributor draw'), 'MW'),
  'fireint' => (tr('Fire interval'), 's'),
  'clip' => (tr('Magazine'), ''),
  'ammo' => (tr('Ammunition'), ''),
  'reload' => (tr('Reload time'), 's'),
  'protection' => (tr('Protection'), ''),
  'jumpboost' => (tr('Jump boost'), 'ly'),
  'repair' => (tr('Repair'), ''),
  'boot' => (tr('Boot time'), 's'),
  'burst' => (tr('Burst'), ''),
  'burstrof' => (tr('Burst rate of fire'), ''),
  'rof' => (tr('Rate of fire'), ''),
  'shotspeed' => (tr('Shot speed'), 'm/s'),
  'jitter' => (tr('Jitter'), '°'),
  'spinup' => (tr('Spin-up time'), 's'),
  'angle' => (tr('Scan angle'), '°'),
  'scantime' => (tr('Scan time'), 's'),
  'facinglimit' => (tr('Facing limit'), '°'),
  'proberadius' => (tr('Probe radius'), ''),
  'ranget' => (tr('Target range'), 'm'),
  'optmul' => (tr('Optimal multiplier'), ''),
  'hullboost' => (tr('Hull boost'), ''),
  'fallofffromrange' => (tr('Falloff from range'), ''),
  _ => (key, ''),
};
