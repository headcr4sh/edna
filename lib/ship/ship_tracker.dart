import 'package:edna/player_state/state_table.dart';
import 'package:edna/ship/ship_hull.dart' show hullCapacity;
import 'package:edna/ship/ship_model.dart';
import 'package:edna/ship/shipyard_links.dart' show encodeShipBuild;

/// What the journal says about the ship the commander flies.
///
/// `Loadout` tells the ship and every module; `LoadGame`, `ShipyardSwap` and
/// `SetUserShipName` change which ship it is and what it is called, until the
/// next `Loadout` arrives. `HullDamage`, `RepairDrone`, `Repair`, `RepairAll` and
/// `AfmuRepairs` change health. `ModuleInfo` (with `ModulesInfo.json` as the
/// companion) adds the power draw per module. Jet-cone and reboot events can
/// make the last FSD health report stale.
class ShipTracker {
  static const tables = [
    StateTable(
      'commander_loadout',
      {
        'ship': 'type TEXT',
        'shipId': 'ship_id INTEGER',
        'name': 'name TEXT',
        'ident': 'ident TEXT',
        'hullValue': 'hull_value INTEGER',
        'modulesValue': 'modules_value INTEGER',
        'hullHealth': 'hull_health REAL',
        'hullHealthEstimated': 'hull_health_estimated BOOLEAN',
        'hullCapacity': 'hull_capacity REAL',
        'rebuy': 'rebuy INTEGER',
        'maxJumpRange': 'max_jump_range REAL',
        'unladenMass': 'unladen_mass REAL',
        'fuelMain': 'fuel_main REAL',
        'fuelReserve': 'fuel_reserve REAL',
        'cargoCapacity': 'cargo_capacity INTEGER',
        'buildCode': 'build_code TEXT',
        'fsdHealthStale': 'fsd_health_stale BOOLEAN',
        'fsdSuperchargesSinceReport': 'fsd_supercharges INTEGER',
      },
      children: [
        StateTable(
          'commander_loadout_module',
          {
            'slot': 'slot TEXT',
            'item': 'item TEXT',
            'health': 'health REAL',
            'on': 'enabled BOOLEAN',
            'priority': 'priority INTEGER',
            'power': 'power REAL',
            'blueprint': 'blueprint TEXT',
            'grade': 'grade INTEGER',
            'quality': 'quality REAL',
            'experimental': 'experimental TEXT',
            'maxFuelPerJump': 'max_fuel_per_jump REAL',
          },
          at: 'modules',
          index: 'position',
        ),
      ],
    ),
  ];

  static const events = {
    'Loadout',
    'LoadGame',
    'ShipyardSwap',
    'SetUserShipName',
    'HullDamage',
    'RepairDrone',
    'RepairAll',
    'Repair',
    'AfmuRepairs',
    'JetConeBoost',
    'JetConeDamage',
    'RebootRepair',
    'ModuleInfo',
  };

  /// The [ship] and what is needed to go on from it with [restore].
  Map<String, Object?>? toJson() => switch (_ship) {
    final ship? => {...ship.toJson(), 'hullCapacity': ?_hullCapacity},
    null => null,
  };

  void restore(final Object? json) {
    _ship = ShipLoadout.tryFromJson(json);
    _hullCapacity = json is Map ? _double(json['hullCapacity']) : null;
  }

  ShipLoadout? _ship;
  double? _hullCapacity;

  ShipLoadout? get ship => _ship;

  void clear() {
    _ship = null;
    _hullCapacity = null;
  }

  /// Takes the journal event [json] into account, returns whether the ship
  /// changed. [companion] is the content of the file a `ModuleInfo` event
  /// announces.
  bool apply(final Map<String, dynamic> json, {final Object? companion}) {
    final before = _ship;
    _apply(json, companion);
    return !identical(before, _ship);
  }

  void _apply(final Map<String, dynamic> json, final Object? companion) {
    final ship = _ship;
    switch (json['event']) {
      case 'Loadout':
        final type = _string(json['Ship']);
        if (type == null) return;
        final fuel = json['FuelCapacity'];
        _hullCapacity = hullCapacity(type, json['Modules']);
        _ship = ShipLoadout(
          ship: type,
          shipId: _int(json['ShipID']),
          name: _string(json['ShipName']),
          ident: _string(json['ShipIdent']),
          hullValue: _int(json['HullValue']),
          modulesValue: _int(json['ModulesValue']),
          hullHealth: _double(json['HullHealth']),
          rebuy: _int(json['Rebuy']),
          maxJumpRange: _double(json['MaxJumpRange']),
          unladenMass: _double(json['UnladenMass']),
          fuelMain: fuel is Map ? _double(fuel['Main']) : null,
          fuelReserve: fuel is Map ? _double(fuel['Reserve']) : null,
          cargoCapacity: _int(json['CargoCapacity']),
          modules: [
            if (json['Modules'] is List)
              for (final m in json['Modules'] as List) ?_module(m),
          ],
          buildCode: encodeShipBuild(json),
        );
      case 'LoadGame':
        final type = _string(json['Ship']);
        if (type == null) return;
        if (ship != null && ship.shipId == _int(json['ShipID'])) {
          _ship = ship.copyWith(
            name: _string(json['ShipName']),
            ident: _string(json['ShipIdent']),
          );
        } else {
          _hullCapacity = null;
          _ship = ShipLoadout(
            ship: type,
            shipId: _int(json['ShipID']),
            name: _string(json['ShipName']),
            ident: _string(json['ShipIdent']),
            fuelMain: _double(json['FuelCapacity']),
          );
        }
      case 'ShipyardSwap':
        final type = _string(json['ShipType']);
        if (type == null) return;
        _hullCapacity = null;
        _ship = ShipLoadout(ship: type, shipId: _int(json['ShipID']));
      case 'SetUserShipName':
        if (ship == null) return;
        _ship = ship.copyWith(
          name: _string(json['UserShipName']),
          ident: _string(json['UserShipId']),
        );
      case 'HullDamage':
        if (ship == null || json['PlayerPilot'] == false) return;
        final health = _double(json['Health']);
        if (health == null || json['Fighter'] == true) return;
        _ship = ship.copyWith(hullHealth: health);
      case 'RepairDrone':
        final points = _double(json['HullRepaired']);
        final health = ship?.hullHealth;
        if (ship == null ||
            health == null ||
            !health.isFinite ||
            points == null ||
            !points.isFinite ||
            points <= 0) {
          return;
        }
        final capacity = _hullCapacity;
        // A repair invalidates the old percentage even on an unknown build.
        _ship = capacity == null
            ? ship.copyWith(clearHullHealth: true)
            : ship.copyWith(
                hullHealth: (health + points / capacity).clamp(0, 1).toDouble(),
                hullHealthEstimated: true,
              );
      case 'RepairAll':
        if (ship == null) return;
        _ship = ship.copyWith(
          hullHealth: 1,
          modules: [for (final m in ship.modules) m.copyWith(health: 1)],
          fsdHealthStale: false,
          fsdSuperchargesSinceReport: 0,
        );
      case 'Repair':
        if (ship == null) return;
        final items = <String>[
          ?_string(json['Item']),
          if (json['Items'] is List)
            for (final i in json['Items'] as List)
              if (i is String) i,
        ].map(_moduleKey).toSet();
        if (items.isEmpty) return;
        final all = items.contains('all');
        final fsd = ship.frameShiftDrive;
        final repairedFsd = all || (fsd != null && _matchesModule(items, fsd));
        _ship = ship.copyWith(
          hullHealth: all || items.contains('hull') ? 1 : null,
          modules: [
            for (final m in ship.modules)
              all || _matchesModule(items, m) ? m.copyWith(health: 1) : m,
          ],
          fsdHealthStale: repairedFsd ? false : null,
          fsdSuperchargesSinceReport: repairedFsd ? 0 : null,
        );
      case 'AfmuRepairs':
        if (ship == null) return;
        final name = _string(json['Module']);
        final health =
            _double(json['Health']) ??
            (json['FullyRepaired'] == true ? 1.0 : null);
        if (name == null || health == null) return;
        final items = {_moduleKey(name)};
        final fsd = ship.frameShiftDrive;
        final repairedFsd = fsd != null && _matchesModule(items, fsd);
        _ship = ship.copyWith(
          modules: [
            for (final m in ship.modules)
              _matchesModule(items, m) ? m.copyWith(health: health) : m,
          ],
          fsdHealthStale: repairedFsd ? false : null,
          fsdSuperchargesSinceReport: repairedFsd ? 0 : null,
        );
      case 'JetConeBoost':
        if (ship == null) return;
        _ship = ship.copyWith(
          fsdHealthStale: true,
          fsdSuperchargesSinceReport: ship.fsdSuperchargesSinceReport + 1,
        );
      case 'JetConeDamage' || 'RebootRepair':
        final fsd = ship?.frameShiftDrive;
        if (ship == null || fsd == null || ship.fsdHealthStale) return;
        final targets = <String>[
          ?_string(json['Module']),
          if (json['Modules'] is List)
            for (final m in json['Modules'] as List) ?_string(m),
        ].map(_moduleKey).toSet();
        if (_matchesModule(targets, fsd)) {
          _ship = ship.copyWith(fsdHealthStale: true);
        }
      case 'ModuleInfo':
        if (ship == null ||
            companion is! Map ||
            companion['Modules'] is! List) {
          return;
        }
        final info = <String, Map<dynamic, dynamic>>{
          for (final m in companion['Modules'] as List)
            if (m is Map && m['Slot'] is String) m['Slot'] as String: m,
        };
        var changed = false;
        final modules = [
          for (final m in ship.modules)
            if (info[m.slot] case final i?)
              () {
                final power = _double(i['Power']);
                final priority = _int(i['Priority']);
                if (power == m.power && priority == m.priority) return m;
                changed = true;
                return m.copyWith(power: power, priority: priority);
              }()
            else
              m,
        ];
        if (changed) _ship = ship.copyWith(modules: modules);
    }
  }

  static String _moduleKey(final String name) =>
      name.toLowerCase().replaceAll(RegExp(r'^\$|(?:_name)?;$'), '');

  static bool _matchesModule(final Set<String> keys, final ShipModule module) =>
      keys.contains(_moduleKey(module.item)) ||
      keys.contains(module.slot.toLowerCase());

  static ShipModule? _module(final Object? m) {
    if (m is! Map) return null;
    final slot = _string(m['Slot']);
    final item = _string(m['Item']);
    if (slot == null || item == null) return null;
    final eng = m['Engineering'];
    final modifiers = eng is Map ? eng['Modifiers'] : null;
    final maxFuel = modifiers is List
        ? modifiers
              .whereType<Map<Object?, Object?>>()
              .where((entry) => entry['Label'] == 'MaxFuelPerJump')
              .firstOrNull
        : null;
    return ShipModule(
      slot: slot,
      item: item,
      health: _double(m['Health']),
      on: m['On'] is bool ? m['On'] as bool : null,
      priority: _int(m['Priority']),
      blueprint: eng is Map ? _string(eng['BlueprintName']) : null,
      grade: eng is Map ? _int(eng['Level']) : null,
      quality: eng is Map ? _double(eng['Quality']) : null,
      experimental: eng is Map ? _string(eng['ExperimentalEffect']) : null,
      maxFuelPerJump: _double(maxFuel?['Value']),
    );
  }

  static String? _string(final Object? v) =>
      v is String && v.isNotEmpty ? v : null;
  static int? _int(final Object? v) => v is num ? v.toInt() : null;
  static double? _double(final Object? v) => v is num ? v.toDouble() : null;
}
