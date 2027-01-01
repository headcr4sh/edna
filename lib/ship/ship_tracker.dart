import 'package:edna/fleet/fleet_manifest.dart' show isNoShip;
import 'package:edna/player_state/state_table.dart';
import 'package:edna/ship/ship_hull.dart' show hullCapacity;
import 'package:edna/ship/ship_model.dart';
import 'package:edna/ship/shipyard_links.dart'
    show craftedEffect, deferShipBuild, engineerShipBuild;

typedef _Fitted = ({ShipLoadout ship, double? hullCapacity, String? at});

/// What the journal says about the ship the commander flies, and how the others
/// were fitted when they flew them last.
///
/// `Loadout` tells the ship and every module; `LoadGame`, `ShipyardSwap` and
/// `SetUserShipName` change which ship it is and what it is called, until the
/// next `Loadout` arrives. `HullDamage`, `RepairDrone`, `Repair`, `RepairAll` and
/// `AfmuRepairs` change health. `ModuleInfo` (with `ModulesInfo.json` as the
/// companion) adds the power draw per module. `EngineerCraft` changes a module:
/// the game writes no `Loadout` after it, the figures of the whole ship - its
/// jump range, its mass - stay those of the last one until the next. Jet-cone and reboot events can
/// make the last FSD health report stale.
class ShipTracker {
  static const tables = [
    StateTable(
      'commander_loadout',
      {
        'current': 'current BOOLEAN',
        'at': 'at TEXT',
        'ship': 'type TEXT',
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
          },
          at: 'modules',
          index: 'position',
          children: [
            StateTable(
              'commander_loadout_modifier',
              {
                'label': 'label TEXT',
                'value': 'value REAL',
                'text': 'text TEXT',
                'original': 'original REAL',
                'lessIsGood': 'less_is_good BOOLEAN',
              },
              at: 'modifiers',
              index: 'modifier',
            ),
          ],
        ),
      ],
      index: 'ship_id',
      keyed: true,
    ),
  ];

  static const events = {
    'Loadout',
    'LoadGame',
    'ShipyardSwap',
    'ShipyardBuy',
    'ShipyardSell',
    'SellShipOnRebuy',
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
    'EngineerCraft',
  };

  /// The ships by their ID, and what is needed to go on from them with
  /// [restore].
  Map<String, Object?> toJson() => {
    for (final MapEntry(key: id, value: entry) in _others.entries)
      '$id': _entry(entry),
    if (_ship case final ship?)
      '${ship.shipId ?? _unknownId}': {
        ..._entry((ship: ship, hullCapacity: _hullCapacity, at: _at)),
        'current': true,
      },
  };

  static Map<String, Object?> _entry(final _Fitted entry) => {
    ...entry.ship.toJson(),
    'hullCapacity': ?entry.hullCapacity,
    'at': ?entry.at,
  };

  void restore(final Object? json) {
    clear();
    if (json is! Map) return;
    for (final MapEntry(:key, :value) in json.entries) {
      final id = int.parse('$key');
      final ship = ShipLoadout.tryFromJson({
        ...value as Map,
        if (id != _unknownId) 'shipId': id,
      });
      if (ship == null) continue;
      final entry = (
        ship: ship,
        hullCapacity: _double(value['hullCapacity']),
        at: _string(value['at']),
      );
      if (value['current'] == true) {
        _fly(entry);
      } else {
        _others[id] = entry;
      }
    }
  }

  static const _unknownId = -1;

  /// The ships not flown now, as they were left.
  final Map<int, _Fitted> _others = {};

  ShipLoadout? _ship;
  double? _hullCapacity;

  /// When the game told how [_ship] is fitted.
  String? _at;

  ShipLoadout? get ship => _ship;

  /// The IDs of all ships whose modules are known.
  Set<int> get fitted => {
    ..._others.keys,
    if (_ship case ShipLoadout(
      :final shipId?,
      :final modules,
    ) when modules.isNotEmpty)
      shipId,
  };

  /// How the ship [id] was fitted when the commander flew it last, and when
  /// the game told so; `null` if the journal did not tell.
  ({ShipLoadout ship, DateTime? at})? loadoutOf(final int id) {
    final entry = _ship?.shipId == id
        ? (ship: _ship!, hullCapacity: _hullCapacity, at: _at)
        : _others[id];
    return entry == null || entry.ship.modules.isEmpty
        ? null
        : (ship: entry.ship, at: DateTime.tryParse(entry.at ?? ''));
  }

  void clear() {
    _others.clear();
    _ship = null;
    _hullCapacity = null;
    _at = null;
  }

  void _fly(final _Fitted? entry) {
    _ship = entry?.ship;
    _hullCapacity = entry?.hullCapacity;
    _at = entry?.at;
  }

  /// Puts the ship flown now to the [_others], unless it is the one with the
  /// new [id].
  void _leave(final int? id) {
    final ship = _ship;
    if (ship?.shipId case final old? when old != id) {
      if (ship!.modules.isNotEmpty) {
        _others[old] = (ship: ship, hullCapacity: _hullCapacity, at: _at);
      }
    }
  }

  /// The commander boards the ship [id] of this [type]: it is as they left
  /// it, until `Loadout` tells more.
  void _board(final String type, final int? id, {final double? fuelMain}) {
    _leave(id);
    final known = _others.remove(id);
    _fly(
      known != null && known.ship.ship.toLowerCase() == type.toLowerCase()
          ? known
          : (
              ship: ShipLoadout(ship: type, shipId: id, fuelMain: fuelMain),
              hullCapacity: null,
              at: null,
            ),
    );
  }

  void _sell(final Object? id) {
    if (id is! int) return;
    _others.remove(id);
    if (_ship?.shipId == id) _fly(null);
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
        _leave(_int(json['ShipID']));
        _others.remove(_int(json['ShipID']));
        _at = _string(json['timestamp']);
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
          createBuildCode: deferShipBuild(json),
        );
      case 'LoadGame':
        final type = _string(json['Ship']);
        // On foot the ship is the one left behind.
        if (type == null || isNoShip(type)) return;
        final id = _int(json['ShipID']);
        if (ship == null || ship.shipId != id) {
          _board(type, id, fuelMain: _double(json['FuelCapacity']));
        }
        _ship = _ship!.copyWith(
          name: _string(json['ShipName']),
          ident: _string(json['ShipIdent']),
        );
      case 'ShipyardSwap':
        final type = _string(json['ShipType']);
        if (type == null) return;
        _board(type, _int(json['ShipID']));
        _sell(json['SellShipID']);
      case 'ShipyardBuy' || 'ShipyardSell' || 'SellShipOnRebuy':
        _sell(json['SellShipID'] ?? json['SellShipId']);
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
      case 'EngineerCraft':
        final slot = _string(json['Slot']);
        final code = ship?.buildCode;
        if (ship == null || !ship.modules.any((m) => m.slot == slot)) return;
        _ship = ship.copyWith(
          modules: [
            for (final m in ship.modules)
              m.slot == slot ? _engineered(m, json) : m,
          ],
          buildCode: code == null ? null : engineerShipBuild(code, json),
        );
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
      modifiers: eng is Map ? _modifiers(eng['Modifiers']) : const [],
    );
  }

  /// [module] as an `EngineerCraft` leaves it. Another blueprint takes the
  /// experimental effect away, the next grade does not.
  static ShipModule _engineered(
    final ShipModule module,
    final Map<String, dynamic> json,
  ) {
    final blueprint = _string(json['BlueprintName']);
    return ShipModule(
      slot: module.slot,
      item: _string(json['Module']) ?? module.item,
      health: module.health,
      on: module.on,
      priority: module.priority,
      power: module.power,
      blueprint: blueprint,
      grade: _int(json['Level']),
      quality: _double(json['Quality']),
      experimental:
          craftedEffect(json) ??
          (blueprint == module.blueprint ? module.experimental : null),
      modifiers: _modifiers(json['Modifiers']),
    );
  }

  static List<ModuleModifier> _modifiers(final Object? list) => [
    if (list is List)
      for (final m in list)
        if (m case {'Label': final String label})
          ModuleModifier(
            label,
            value: _double(m['Value']),
            text: _string(m['ValueStr']),
            original: _double(m['OriginalValue']),
            lessIsGood: m['LessIsGood'] is num ? m['LessIsGood'] != 0 : null,
          ),
  ];

  static String? _string(final Object? v) =>
      v is String && v.isNotEmpty ? v : null;
  static int? _int(final Object? v) => v is num ? v.toInt() : null;
  static double? _double(final Object? v) => v is num ? v.toDouble() : null;
}
