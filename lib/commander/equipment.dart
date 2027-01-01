import 'package:edna/player_state/state_table.dart' show StateTable;

String? _text(final Object? value) =>
    // The game leaves some names as `$TacticalSuit_Class1_Name;`.
    value is String && value.trim().isNotEmpty && !value.startsWith(r'$')
    ? value
    : null;
int? _int(final Object? value) => value is num ? value.toInt() : null;

/// A suit or a weapon for use on foot.
final class Gear {
  const Gear({required this.type, this.grade, this.name, this.mods = const []});

  /// The internal name in lower case, that of a suit without its grade:
  /// `tacticalsuit`, `wpn_m_sniper_plasma_charged`.
  final String type;

  /// 1 to 5.
  final int? grade;

  /// As the game calls it, if it told.
  final String? name;

  /// The internal names of the modifications, see `gearModName`.
  final List<String> mods;

  Map<String, Object?> toJson() => {
    'type': type,
    'grade': ?grade,
    'name': ?name,
    'mods': mods,
  };

  static Gear? tryFromJson(final Object? json) =>
      json is! Map || json['type'] is! String
      ? null
      : Gear(
          type: json['type'] as String,
          grade: _int(json['grade']),
          name: _text(json['name']),
          mods: [
            if (json['mods'] case final List<Object?> mods)
              for (final mod in mods)
                if (mod is String) mod,
          ],
        );
}

/// A set of a suit and weapons the commander put together.
final class SuitLoadout {
  const SuitLoadout({
    this.name,
    this.suit,
    this.weapons = const {},
    this.current = false,
  });

  final String? name;

  /// The ID of the suit.
  final int? suit;

  /// The IDs of the weapons by their slot: `PrimaryWeapon1`.
  final Map<String, int> weapons;

  /// Whether it is the one worn last.
  final bool current;

  SuitLoadout copyWith({
    final String? name,
    final Map<String, int>? weapons,
    final bool? current,
  }) => SuitLoadout(
    name: name ?? this.name,
    suit: suit,
    weapons: weapons ?? this.weapons,
    current: current ?? this.current,
  );

  Map<String, Object?> toJson() => {
    'name': ?name,
    'suit': ?suit,
    if (current) 'current': true,
    'weapons': weapons,
  };

  static SuitLoadout? tryFromJson(final Object? json) => json is! Map
      ? null
      : SuitLoadout(
          name: _text(json['name']),
          suit: _int(json['suit']),
          current: json['current'] == true,
          weapons: {
            if (json['weapons'] case final Map<Object?, Object?> weapons)
              for (final MapEntry(:key, :value) in weapons.entries)
                if (value is int) '$key': value,
          },
        );
}

/// A pilot the commander hired for their fighter bay.
final class HiredPilot {
  const HiredPilot({
    required this.name,
    this.faction,
    this.combatRank,
    this.active,
  });

  final String name;
  final String? faction;
  final int? combatRank;

  /// Whether they are on duty, or on shore leave; `null` if not told.
  final bool? active;

  HiredPilot copyWith({final int? combatRank, final bool? active}) =>
      HiredPilot(
        name: name,
        faction: faction,
        combatRank: combatRank ?? this.combatRank,
        active: active ?? this.active,
      );

  Map<String, Object?> toJson() => {
    'name': name,
    'faction': ?faction,
    'combatRank': ?combatRank,
    'active': ?active,
  };

  static HiredPilot? tryFromJson(final Object? json) =>
      json is! Map || json['name'] is! String
      ? null
      : HiredPilot(
          name: json['name'] as String,
          faction: _text(json['faction']),
          combatRank: _int(json['combatRank']),
          active: json['active'] is bool ? json['active'] as bool : null,
        );
}

/// The suits, the weapons for use on foot, the sets made of them and the
/// hired pilots, each by the ID the game gave them: as far as the journal told
/// of them, which lists none of these as a whole.
final class Equipment {
  const Equipment({
    this.suits = const {},
    this.weapons = const {},
    this.loadouts = const {},
    this.crew = const {},
  });

  final Map<int, Gear> suits;
  final Map<int, Gear> weapons;
  final Map<int, SuitLoadout> loadouts;
  final Map<int, HiredPilot> crew;

  bool get hasGear =>
      suits.isNotEmpty || weapons.isNotEmpty || loadouts.isNotEmpty;
  bool get isEmpty => !hasGear && crew.isEmpty;

  Map<String, Object?> toJson() => {
    'suits': {for (final e in suits.entries) '${e.key}': e.value.toJson()},
    'weapons': {for (final e in weapons.entries) '${e.key}': e.value.toJson()},
    'loadouts': {
      for (final e in loadouts.entries) '${e.key}': e.value.toJson(),
    },
    'crew': {for (final e in crew.entries) '${e.key}': e.value.toJson()},
  };

  static Equipment tryFromJson(final Object? json) {
    if (json is! Map) return const Equipment();
    Map<int, T> read<T>(final String at, final T? Function(Object?) of) => {
      if (json[at] case final Map<Object?, Object?> entries)
        for (final MapEntry(:key, :value) in entries.entries)
          if ((int.tryParse('$key'), of(value)) case (
            final int id,
            final T entry?,
          ))
            id: entry,
    };
    return Equipment(
      suits: read('suits', Gear.tryFromJson),
      weapons: read('weapons', Gear.tryFromJson),
      loadouts: read('loadouts', SuitLoadout.tryFromJson),
      crew: read('crew', HiredPilot.tryFromJson),
    );
  }
}

/// Folds the journal into the [Equipment].
class EquipmentTracker {
  static const _gear = {
    'type': 'type TEXT',
    'grade': 'grade INTEGER',
    'name': 'name TEXT',
    'mods': 'mods TEXT_LIST',
  };

  static const tables = [
    StateTable(
      'commander_suit',
      _gear,
      at: 'suits',
      index: 'suit_id',
      keyed: true,
    ),
    StateTable(
      'commander_weapon',
      _gear,
      at: 'weapons',
      index: 'weapon_id',
      keyed: true,
    ),
    StateTable(
      'commander_suit_loadout',
      {
        'name': 'name TEXT',
        'suit': 'suit_id INTEGER',
        'current': 'current BOOLEAN',
      },
      at: 'loadouts',
      index: 'loadout_id',
      keyed: true,
      children: [
        StateTable(
          'commander_suit_loadout_weapon',
          {'#': 'slot TEXT', '': 'weapon_id INTEGER'},
          at: 'weapons',
          index: 'position',
        ),
      ],
    ),
    StateTable(
      'commander_crew',
      {
        'name': 'name TEXT',
        'faction': 'faction TEXT',
        'combatRank': 'combat_rank INTEGER',
        'active': 'active BOOLEAN',
      },
      at: 'crew',
      index: 'crew_id',
      keyed: true,
    ),
  ];

  static const events = {
    'BuySuit',
    'SellSuit',
    'UpgradeSuit',
    'BuyWeapon',
    'SellWeapon',
    'UpgradeWeapon',
    'SuitLoadout',
    'CreateSuitLoadout',
    'SwitchSuitLoadout',
    'DeleteSuitLoadout',
    'RenameSuitLoadout',
    'LoadoutEquipModule',
    'LoadoutRemoveModule',
    'CrewHire',
    'CrewFire',
    'CrewAssign',
    'NpcCrewPaidWage',
    'NpcCrewRank',
  };

  Equipment _state = const Equipment();
  Equipment get state => _state;

  void clear() => _state = const Equipment();
  Object? toJson() => _state.toJson();
  void restore(final Object? json) => _state = Equipment.tryFromJson(json);

  /// Takes the journal event [json] into account; returns whether anything
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    if (!events.contains(json['event'])) return false;
    // A wage payment can identify a pilot we haven't met before, but
    // changes nothing about a known pilot or any of the equipment.
    if (json['event'] == 'NpcCrewPaidWage') {
      final pilot = _int(json['CrewID'] ?? json['NpcCrewId']);
      if (pilot == null || _state.crew.containsKey(pilot)) return false;
    }
    final before = _state.toJson().toString();
    final suits = {..._state.suits};
    final weapons = {..._state.weapons};
    final loadouts = {..._state.loadouts};
    final crew = {..._state.crew};
    _fold(json, suits, weapons, loadouts, crew);
    _state = Equipment(
      suits: suits,
      weapons: weapons,
      loadouts: loadouts,
      crew: crew,
    );
    return _state.toJson().toString() != before;
  }

  static void _fold(
    final Map<String, dynamic> json,
    final Map<int, Gear> suits,
    final Map<int, Gear> weapons,
    final Map<int, SuitLoadout> loadouts,
    final Map<int, HiredPilot> crew,
  ) {
    final suit = _int(json['SuitID']);
    final weapon = _int(json['SuitModuleID']);
    final loadout = _int(json['LoadoutID']);
    final pilot = _int(json['CrewID'] ?? json['NpcCrewId']);
    switch (json['event']) {
      case 'BuySuit' || 'UpgradeSuit' when suit != null:
        _take(suits, suit, json, 'Name', 'SuitMods');
      case 'SellSuit' when suit != null:
        suits.remove(suit);
        loadouts.removeWhere((_, l) => l.suit == suit);
      case 'BuyWeapon' || 'UpgradeWeapon' when weapon != null:
        _take(weapons, weapon, json, 'Name', 'WeaponMods');
      case 'SellWeapon' when weapon != null:
        weapons.remove(weapon);
        loadouts.updateAll((_, l) => _without(l, weapon));
      case 'SuitLoadout' || 'CreateSuitLoadout' || 'SwitchSuitLoadout'
          when loadout != null && suit != null:
        _take(suits, suit, json, 'SuitName', 'SuitMods');
        final slots = <String, int>{};
        if (json['Modules'] case final List<Object?> modules) {
          for (final m in modules) {
            if (m is! Map || m['SlotName'] is! String) continue;
            final id = _int(m['SuitModuleID']);
            if (id == null) continue;
            _take(weapons, id, m, 'ModuleName', 'WeaponMods');
            slots[m['SlotName'] as String] = id;
          }
        }
        final worn = json['event'] != 'CreateSuitLoadout';
        if (worn) {
          loadouts.updateAll((_, l) => l.copyWith(current: false));
        }
        loadouts[loadout] = SuitLoadout(
          name: _text(json['LoadoutName']) ?? loadouts[loadout]?.name,
          suit: suit,
          weapons: slots,
          current: worn || (loadouts[loadout]?.current ?? false),
        );
      case 'DeleteSuitLoadout':
        loadouts.remove(loadout);
      case 'RenameSuitLoadout':
        if (loadouts[loadout] case final known?) {
          loadouts[loadout!] = known.copyWith(name: _text(json['LoadoutName']));
        }
      case 'LoadoutEquipModule' when weapon != null:
        _take(weapons, weapon, json, 'ModuleName', 'WeaponMods');
        if ((loadouts[loadout], json['SlotName']) case (
          final known?,
          final String slot,
        )) {
          loadouts[loadout!] = known.copyWith(
            weapons: {...known.weapons, slot: weapon},
          );
        }
      case 'LoadoutRemoveModule' when weapon != null:
        if (loadouts[loadout] case final known?) {
          loadouts[loadout!] = _without(known, weapon);
        }
      case 'CrewFire':
        crew.remove(pilot);
      case _ when pilot != null:
        final name = _text(json['Name']) ?? _text(json['NpcCrewName']);
        if (name == null) return;
        final known = crew[pilot] ?? HiredPilot(name: name);
        crew[pilot] = switch (json['event']) {
          'CrewHire' => HiredPilot(
            name: name,
            faction: _text(json['Faction']),
            combatRank: _int(json['CombatRank']),
          ),
          'CrewAssign' => known.copyWith(active: json['Role'] == 'Active'),
          'NpcCrewRank' => known.copyWith(combatRank: _int(json['RankCombat'])),
          _ => known,
        };
    }
  }

  static SuitLoadout _without(final SuitLoadout loadout, final int weapon) =>
      loadout.weapons.containsValue(weapon)
      ? loadout.copyWith(
          weapons: {...loadout.weapons}..removeWhere((_, id) => id == weapon),
        )
      : loadout;

  static final _grade = RegExp(r'_class(\d)$');

  /// Takes what [json] says about the suit or weapon [id].
  static void _take(
    final Map<int, Gear> to,
    final int id,
    final Map<dynamic, dynamic> json,
    final String nameKey,
    final String modsKey,
  ) {
    final symbol = json[nameKey];
    if (symbol is! String || symbol.isEmpty) return;
    final type = symbol.toLowerCase().replaceAll(RegExp(r'^\$|_name;$'), '');
    // That of a suit is part of its name; the class told is the new one.
    final grade =
        _int(json['Class']) ??
        int.tryParse(_grade.firstMatch(type)?.group(1) ?? '');
    final known = to[id];
    to[id] = Gear(
      type: type.replaceFirst(_grade, ''),
      grade: grade ?? known?.grade,
      name: _text(json['${nameKey}_Localised']) ?? known?.name,
      mods: json[modsKey] is List
          ? [
              for (final mod in json[modsKey] as List)
                if (mod is String) mod.toLowerCase(),
            ]
          : known?.mods ?? const [],
    );
  }
}
