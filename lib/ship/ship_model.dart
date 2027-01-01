/// What engineering made of a figure of a module: a `Modifiers` entry of the
/// journal, named as the game names it.
class ModuleModifier {
  const ModuleModifier(
    this.label, {
    this.value,
    this.text,
    this.original,
    this.lessIsGood,
  });

  /// E.g. `FSDOptimalMass`.
  final String label;
  final double? value;

  /// The [value] of those which are no number, e.g. the damage type.
  final String? text;

  /// The figure of the stock module.
  final double? original;
  final bool? lessIsGood;

  Map<String, Object?> toJson() => {
    'label': label,
    'value': ?value,
    'text': ?text,
    'original': ?original,
    'lessIsGood': ?lessIsGood,
  };

  static ModuleModifier? tryFromJson(final Object? json) =>
      json is! Map || json['label'] is! String
      ? null
      : ModuleModifier(
          json['label'] as String,
          value: (json['value'] as num?)?.toDouble(),
          text: json['text'] as String?,
          original: (json['original'] as num?)?.toDouble(),
          lessIsGood: json['lessIsGood'] as bool?,
        );
}

/// A module fitted to a ship.
class ShipModule {
  const ShipModule({
    required this.slot,
    required this.item,
    this.health,
    this.on,
    this.priority,
    this.power,
    this.blueprint,
    this.grade,
    this.quality,
    this.experimental,
    this.modifiers = const [],
  });

  /// The slot, e.g. `FrameShiftDrive` or `MediumHardpoint2`.
  final String slot;

  /// The internal name, e.g. `int_hyperdrive_size5_class5`.
  final String item;

  /// 0 to 1.
  final double? health;
  final bool? on;
  final int? priority;

  /// Power draw in MW, from `ModulesInfo.json`.
  final double? power;

  /// The engineering blueprint, e.g. `FSD_LongRange`, if engineered.
  final String? blueprint;
  final int? grade;

  /// How far the [grade] is rolled, 0 to 1.
  final double? quality;

  /// The experimental effect, e.g. `special_fsd_heavy`, if any.
  final String? experimental;

  /// What the engineer changed.
  final List<ModuleModifier> modifiers;

  /// The engineered FSD fuel limit in tons, where the journal specifies it.
  double? get maxFuelPerJump =>
      modifiers.where((m) => m.label == 'MaxFuelPerJump').firstOrNull?.value;

  ShipModule copyWith({
    final double? health,
    final int? priority,
    final double? power,
  }) => ShipModule(
    slot: slot,
    item: item,
    health: health ?? this.health,
    on: on,
    priority: priority ?? this.priority,
    power: power ?? this.power,
    blueprint: blueprint,
    grade: grade,
    quality: quality,
    experimental: experimental,
    modifiers: modifiers,
  );

  Map<String, Object?> toJson() => {
    'slot': slot,
    'item': item,
    'health': ?health,
    'on': ?on,
    'priority': ?priority,
    'power': ?power,
    'blueprint': ?blueprint,
    'grade': ?grade,
    'quality': ?quality,
    'experimental': ?experimental,
    if (modifiers.isNotEmpty)
      'modifiers': [for (final m in modifiers) m.toJson()],
  };

  static ShipModule? tryFromJson(final Object? json) {
    if (json is! Map || json['slot'] is! String || json['item'] is! String) {
      return null;
    }
    return ShipModule(
      slot: json['slot'] as String,
      item: json['item'] as String,
      health: json['health'] is num ? (json['health'] as num).toDouble() : null,
      on: json['on'] is bool ? json['on'] as bool : null,
      priority: json['priority'] is int ? json['priority'] as int : null,
      power: json['power'] is num ? (json['power'] as num).toDouble() : null,
      blueprint: json['blueprint'] is String
          ? json['blueprint'] as String
          : null,
      grade: json['grade'] is int ? json['grade'] as int : null,
      quality: json['quality'] is num
          ? (json['quality'] as num).toDouble()
          : null,
      experimental: json['experimental'] is String
          ? json['experimental'] as String
          : null,
      modifiers: [
        if (json['modifiers'] case final List<Object?> modifiers)
          for (final m in modifiers) ?ModuleModifier.tryFromJson(m),
      ],
    );
  }
}

/// The ship the commander flies, with everything fitted to it.
class ShipLoadout {
  const ShipLoadout({
    required this.ship,
    this.shipId,
    this.name,
    this.ident,
    this.hullValue,
    this.modulesValue,
    this.hullHealth,
    this.hullHealthEstimated = false,
    this.rebuy,
    this.maxJumpRange,
    this.unladenMass,
    this.fuelMain,
    this.fuelReserve,
    this.cargoCapacity,
    this.modules = const [],
    this._buildCode,
    this._createBuildCode,
    this.fsdHealthStale = false,
    this.fsdSuperchargesSinceReport = 0,
  });

  /// The internal ship type, e.g. `typex_3`.
  final String ship;
  final int? shipId;
  final String? name;
  final String? ident;
  final int? hullValue;
  final int? modulesValue;

  /// 0 to 1.
  final double? hullHealth;

  /// Based on limpet repairs since the last absolute reading.
  final bool hullHealthEstimated;
  final int? rebuy;

  /// In light years.
  final double? maxJumpRange;
  final double? unladenMass;

  /// Tank sizes in tons.
  final double? fuelMain;
  final double? fuelReserve;
  final int? cargoCapacity;
  final List<ShipModule> modules;

  /// The fitted FSD, across drive variants.
  ShipModule? get frameShiftDrive => modules
      .where((m) => m.slot.toLowerCase() == 'frameshiftdrive')
      .firstOrNull;

  /// Whether an event may have changed the FSD without reporting its health.
  final bool fsdHealthStale;

  /// Successful jet-cone supercharges since the last FSD condition report.
  final int fsdSuperchargesSinceReport;

  /// The last `Loadout` of the ship as EDSY and Coriolis read it, see
  /// `Shipyard`; `null` until the game wrote one for this ship.
  String? get buildCode => _buildCode ?? _createBuildCode?.call();
  final String? _buildCode;
  final String Function()? _createBuildCode;

  ShipLoadout copyWith({
    final String? ship,
    final int? shipId,
    final String? name,
    final String? ident,
    final double? hullHealth,
    final bool hullHealthEstimated = false,
    final bool clearHullHealth = false,
    final List<ShipModule>? modules,
    final bool clearModules = false,
    final bool? fsdHealthStale,
    final int? fsdSuperchargesSinceReport,
    final String? buildCode,
  }) => ShipLoadout(
    ship: ship ?? this.ship,
    shipId: shipId ?? this.shipId,
    name: name ?? this.name,
    ident: ident ?? this.ident,
    hullValue: clearModules ? null : hullValue,
    modulesValue: clearModules ? null : modulesValue,
    hullHealth: clearHullHealth ? null : hullHealth ?? this.hullHealth,
    hullHealthEstimated:
        !clearHullHealth &&
        (hullHealth == null ? this.hullHealthEstimated : hullHealthEstimated),
    rebuy: clearModules ? null : rebuy,
    maxJumpRange: clearModules ? null : maxJumpRange,
    unladenMass: clearModules ? null : unladenMass,
    fuelMain: fuelMain,
    fuelReserve: fuelReserve,
    cargoCapacity: clearModules ? null : cargoCapacity,
    modules: clearModules ? const [] : (modules ?? this.modules),
    buildCode: clearModules ? null : buildCode ?? _buildCode,
    createBuildCode: clearModules || buildCode != null
        ? null
        : _createBuildCode,
    fsdHealthStale: !clearModules && (fsdHealthStale ?? this.fsdHealthStale),
    fsdSuperchargesSinceReport: clearModules
        ? 0
        : fsdSuperchargesSinceReport ?? this.fsdSuperchargesSinceReport,
  );

  Map<String, Object?> toJson() => {
    'ship': ship,
    'shipId': ?shipId,
    'name': ?name,
    'ident': ?ident,
    'hullValue': ?hullValue,
    'modulesValue': ?modulesValue,
    'hullHealth': ?hullHealth,
    if (hullHealthEstimated) 'hullHealthEstimated': true,
    'rebuy': ?rebuy,
    'maxJumpRange': ?maxJumpRange,
    'unladenMass': ?unladenMass,
    'fuelMain': ?fuelMain,
    'fuelReserve': ?fuelReserve,
    'cargoCapacity': ?cargoCapacity,
    'modules': [for (final m in modules) m.toJson()],
    'buildCode': ?buildCode,
    if (fsdHealthStale) 'fsdHealthStale': true,
    if (fsdSuperchargesSinceReport > 0)
      'fsdSuperchargesSinceReport': fsdSuperchargesSinceReport,
  };

  static ShipLoadout? tryFromJson(final Object? json) {
    if (json is! Map || json['ship'] is! String) return null;
    double? d(final String k) =>
        json[k] is num ? (json[k] as num).toDouble() : null;
    int? i(final String k) => json[k] is num ? (json[k] as num).toInt() : null;
    String? s(final String k) => json[k] is String ? json[k] as String : null;
    return ShipLoadout(
      ship: json['ship'] as String,
      shipId: i('shipId'),
      name: s('name'),
      ident: s('ident'),
      hullValue: i('hullValue'),
      modulesValue: i('modulesValue'),
      hullHealth: d('hullHealth'),
      hullHealthEstimated: json['hullHealthEstimated'] == true,
      rebuy: i('rebuy'),
      maxJumpRange: d('maxJumpRange'),
      unladenMass: d('unladenMass'),
      fuelMain: d('fuelMain'),
      fuelReserve: d('fuelReserve'),
      cargoCapacity: i('cargoCapacity'),
      modules: [
        if (json['modules'] is List)
          for (final m in json['modules'] as List) ?ShipModule.tryFromJson(m),
      ],
      buildCode: s('buildCode'),
      fsdHealthStale: json['fsdHealthStale'] == true,
      fsdSuperchargesSinceReport: i('fsdSuperchargesSinceReport') ?? 0,
    );
  }
}
