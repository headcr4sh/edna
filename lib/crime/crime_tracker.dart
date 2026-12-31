import 'package:edna/player_state/state_table.dart';

/// Who a crime is against: a faction, or since game 4.5 also a Powerplay
/// power, and what it costs.
final class CrimeJurisdiction {
  const CrimeJurisdiction({
    required this.name,
    this.power = false,
    this.fine,
    this.bounty,
    this.confirmed,
  });

  final String name;

  /// Whether [name] is a Powerplay power, not a faction.
  final bool power;
  final int? fine;
  final int? bounty;

  /// Whether the authorities know of the crime (game 4.5); `null` before 4.5,
  /// when every crime was known at once.
  final bool? confirmed;

  Map<String, Object?> toJson() => {
    'name': name,
    if (power) 'power': true,
    'fine': ?fine,
    'bounty': ?bounty,
    'confirmed': ?confirmed,
  };

  static CrimeJurisdiction? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    return CrimeJurisdiction(
      name: json['name'] as String,
      power: json['power'] == true,
      fine: json['fine'] is int ? json['fine'] as int : null,
      bounty: json['bounty'] is int ? json['bounty'] as int : null,
      confirmed: json['confirmed'] is bool ? json['confirmed'] as bool : null,
    );
  }
}

/// A crime the player committed, as `CommitCrime` tells.
final class Crime {
  const Crime({
    required this.at,
    required this.type,
    this.jurisdictions = const [],
    this.victim,
  });

  final DateTime at;

  /// The game's name of the crime, e.g. `assault`, `murder`, `fireInNoFireZone`.
  final String type;

  /// Before game 4.5 one faction, since then also a power.
  final List<CrimeJurisdiction> jurisdictions;
  final String? victim;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'type': type,
    if (jurisdictions.isNotEmpty)
      'jurisdictions': [for (final j in jurisdictions) j.toJson()],
    'victim': ?victim,
  };

  static Crime? tryFromJson(final Object? json) {
    if (json is! Map || json['type'] is! String) return null;
    final at = DateTime.tryParse('${json['at']}');
    if (at == null) return null;
    final list = json['jurisdictions'];
    return Crime(
      at: at,
      type: json['type'] as String,
      jurisdictions: [
        if (list is List)
          for (final j in list) ?CrimeJurisdiction.tryFromJson(j)
        // Saved before game 4.5 was supported: one faction.
        else if (json['faction'] is String)
          ?CrimeJurisdiction.tryFromJson({...json, 'name': json['faction']}),
      ],
      victim: json['victim'] is String ? json['victim'] as String : null,
    );
  }
}

/// What the player has to redeem and what they owe, per faction.
final class CrimeSheet {
  const CrimeSheet({
    this.bountyVouchers = const {},
    this.combatBonds = const {},
    this.fines = const {},
    this.bountiesOnYou = const {},
    this.crimes = const [],
    this.since,
  });

  /// Unredeemed bounty vouchers: credits per faction which pays them.
  final Map<String, int> bountyVouchers;

  /// Unredeemed combat bonds: credits per faction which pays them.
  final Map<String, int> combatBonds;

  /// Unpaid fines, per faction.
  final Map<String, int> fines;

  /// Bounties on the player, per faction.
  final Map<String, int> bountiesOnYou;

  /// The latest crimes, newest last.
  final List<Crime> crimes;

  /// When the counting began, if there may have been something before: the
  /// journals of that time are missing. `null` if nothing is.
  final DateTime? since;

  static int _sum(final Map<String, int> m) =>
      m.values.fold(0, (a, b) => a + b);

  int get totalVouchers => _sum(bountyVouchers);
  int get totalBonds => _sum(combatBonds);
  int get totalFines => _sum(fines);
  int get totalBounties => _sum(bountiesOnYou);

  /// Whether there is nothing to tell.
  bool get isEmpty =>
      bountyVouchers.isEmpty &&
      combatBonds.isEmpty &&
      fines.isEmpty &&
      bountiesOnYou.isEmpty &&
      crimes.isEmpty;

  Map<String, Object?> toJson() => {
    if (bountyVouchers.isNotEmpty) 'bountyVouchers': bountyVouchers,
    if (combatBonds.isNotEmpty) 'combatBonds': combatBonds,
    if (fines.isNotEmpty) 'fines': fines,
    if (bountiesOnYou.isNotEmpty) 'bountiesOnYou': bountiesOnYou,
    if (crimes.isNotEmpty) 'crimes': [for (final c in crimes) c.toJson()],
    'since': ?since?.toIso8601String(),
  };

  static CrimeSheet? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    Map<String, int> credits(final Object? v) => {
      if (v is Map)
        for (final e in v.entries)
          if (e.value is int) '${e.key}': e.value as int,
    };
    return CrimeSheet(
      bountyVouchers: credits(json['bountyVouchers']),
      combatBonds: credits(json['combatBonds']),
      fines: credits(json['fines']),
      bountiesOnYou: credits(json['bountiesOnYou']),
      crimes: [
        if (json['crimes'] is List)
          for (final c in json['crimes'] as List) ?Crime.tryFromJson(c),
      ],
      since: DateTime.tryParse('${json['since']}'),
    );
  }
}

/// Folds the journal into a [CrimeSheet]: `Bounty`, `FactionKillBond` and
/// `CapShipBond` earn vouchers, `RedeemVoucher` cashes them (all, or per
/// faction), `Died` loses them. `CommitCrime` adds fines and bounties,
/// `PayFines`, `PayBounties` and `PayLegacyFines` settle them.
///
/// Since game 4.5 a crime is against `Jurisdictions`, factions and powers,
/// and is owed only once the authorities know of it: when `CommitCrime` says
/// `Confirmed`, or a later `CrimeConfirm` does. The journal does not say when
/// an unconfirmed crime lapses, so such crimes are listed but not owed.
/// `CrimeBountyPayoff` settles them, all of them if `WasGlobalPayoff`.
class CrimeTracker {
  static const int maxCrimes = 50;

  static const tables = [
    StateTable(
      'commander_legal',
      {'complete': 'complete BOOLEAN'},
      children: [
        StateTable(
          'commander_bounty_voucher',
          {'#': 'faction TEXT', '': 'credits INTEGER'},
          at: 'bountyVouchers',
          index: 'position',
        ),
        StateTable(
          'commander_combat_bond',
          {'#': 'faction TEXT', '': 'credits INTEGER'},
          at: 'combatBonds',
          index: 'position',
        ),
        StateTable(
          'commander_fine',
          {'#': 'faction TEXT', '': 'credits INTEGER'},
          at: 'fines',
          index: 'position',
        ),
        StateTable(
          'commander_bounty',
          {'#': 'faction TEXT', '': 'credits INTEGER'},
          at: 'bountiesOnYou',
          index: 'position',
        ),
        StateTable(
          'commander_crime',
          {'at': 'at TEXT', 'type': 'type TEXT', 'victim': 'victim TEXT'},
          at: 'crimes',
          index: 'position',
          children: [
            StateTable(
              'commander_crime_jurisdiction',
              {
                'name': 'name TEXT',
                'power': 'power BOOLEAN',
                'fine': 'fine INTEGER',
                'bounty': 'bounty INTEGER',
                'confirmed': 'confirmed BOOLEAN',
              },
              at: 'jurisdictions',
              index: 'jurisdiction',
            ),
          ],
        ),
      ],
    ),
  ];

  static const events = {
    'NewCommander',
    'Bounty',
    'FactionKillBond',
    'CapShipBond',
    'RedeemVoucher',
    'Died',
    'CommitCrime',
    'CrimeConfirm',
    'CrimeBountyPayoff',
    'PayFines',
    'PayBounties',
    'PayLegacyFines',
  };

  final Map<String, int> _vouchers = {};
  final Map<String, int> _bonds = {};
  final Map<String, int> _fines = {};
  final Map<String, int> _bounties = {};
  final List<Crime> _crimes = [];

  /// Whether nothing can be missing: the journals begin with the commander.
  bool _complete = false;

  CrimeSheet get sheet => sheetSince(null);

  Map<String, Object?> toJson() => {...sheet.toJson(), 'complete': _complete};

  void restore(final Object? json) {
    clear();
    final sheet = CrimeSheet.tryFromJson(json);
    if (sheet == null) return;
    _vouchers.addAll(sheet.bountyVouchers);
    _bonds.addAll(sheet.combatBonds);
    _fines.addAll(sheet.fines);
    _bounties.addAll(sheet.bountiesOnYou);
    _crimes.addAll(sheet.crimes);
    _complete = (json! as Map)['complete'] == true;
  }

  /// The sheet, counted since [first] unless nothing can be missing.
  CrimeSheet sheetSince(final DateTime? first) => CrimeSheet(
    bountyVouchers: Map.unmodifiable(_vouchers),
    combatBonds: Map.unmodifiable(_bonds),
    fines: Map.unmodifiable(_fines),
    bountiesOnYou: Map.unmodifiable(_bounties),
    crimes: List.unmodifiable(_crimes),
    since: _complete ? null : first,
  );

  void clear() {
    _vouchers.clear();
    _bonds.clear();
    _fines.clear();
    _bounties.clear();
    _crimes.clear();
    _complete = false;
  }

  /// Takes the journal event [json] into account; returns whether the sheet
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    switch (json['event']) {
      case 'NewCommander':
        clear();
        _complete = true;
        return true;
      case 'Bounty':
        final rewards = json['Rewards'];
        if (rewards is List && rewards.isNotEmpty) {
          var changed = false;
          for (final r in rewards) {
            if (r is! Map) continue;
            final faction = _faction(r, 'Faction');
            final reward = _int(r['Reward']);
            if (faction == null || reward == null) continue;
            _add(_vouchers, faction, reward);
            changed = true;
          }
          return changed;
        }
        // A bounty of one faction, e.g. on a skimmer.
        final faction = _faction(json, 'Faction');
        final reward = _int(json['Reward']) ?? _int(json['TotalReward']);
        if (faction == null || reward == null) return false;
        _add(_vouchers, faction, reward);
        return true;
      case 'FactionKillBond' || 'CapShipBond':
        final faction = _faction(json, 'AwardingFaction');
        final reward = _int(json['Reward']);
        if (faction == null || reward == null) return false;
        _add(_bonds, faction, reward);
        return true;
      case 'RedeemVoucher':
        final target = switch (json['Type']) {
          'bounty' => _vouchers,
          'CombatBond' => _bonds,
          _ => null,
        };
        if (target == null) return false;
        // A broker keeps a share: the amount is less than what is gone.
        final broker = json['BrokerPercentage'] != null;
        final factions = json['Factions'];
        if (factions is List && factions.isNotEmpty) {
          for (final f in factions) {
            if (f is! Map) continue;
            final faction = _faction(f, 'Faction');
            final amount = broker ? null : _int(f['Amount']);
            if (faction == null || faction.isEmpty) continue;
            _subtract(target, faction, amount);
          }
          return true;
        }
        final faction = _faction(json, 'Faction');
        if (faction == null) {
          // Redeemed without saying whose: everything of the kind.
          target.clear();
        } else {
          _subtract(target, faction, broker ? null : _int(json['Amount']));
        }
        return true;
      case 'Died':
        if (_vouchers.isEmpty && _bonds.isEmpty) return false;
        _vouchers.clear();
        _bonds.clear();
        return true;
      case 'CommitCrime':
        final type = json['CrimeType'];
        if (type is! String) return false;
        final jurisdictions = _jurisdictions(json);
        for (final j in jurisdictions) {
          if (j.confirmed == false) continue;
          if (j.fine case final fine?) _add(_fines, j.name, fine);
          if (j.bounty case final bounty?) _add(_bounties, j.name, bounty);
        }
        final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
        if (at != null) {
          _crimes.add(
            Crime(
              at: at,
              type: type,
              jurisdictions: jurisdictions,
              victim: _faction(json, 'Victim'),
            ),
          );
          if (_crimes.length > maxCrimes) _crimes.removeAt(0);
        }
        return true;
      case 'CrimeConfirm':
        var changed = false;
        for (final j in _entries(json)) {
          final name = _faction(j, 'Name');
          if (name == null) continue;
          if (_int(j['ConfirmedFine']) case final fine? when fine > 0) {
            _add(_fines, name, fine);
            changed = true;
          }
          if (_int(j['ConfirmedBounty']) case final bounty? when bounty > 0) {
            _add(_bounties, name, bounty);
            changed = true;
          }
        }
        return changed;
      case 'CrimeBountyPayoff':
        if (_fines.isEmpty && _bounties.isEmpty) return false;
        final global = json['WasGlobalPayoff'];
        if (global == true || global == 1) {
          _fines.clear();
          _bounties.clear();
          return true;
        }
        for (final j in _entries(json)) {
          final name = _faction(j, 'Name');
          if (name == null) continue;
          _subtract(_fines, name, _int(j['Fine']) ?? 0);
          _subtract(_bounties, name, _int(j['Bounty']) ?? 0);
        }
        return true;
      case 'PayFines':
        return _pay(_fines, json);
      case 'PayBounties':
        return _pay(_bounties, json);
      case 'PayLegacyFines':
        if (_fines.isEmpty) return false;
        _fines.clear();
        return true;
    }
    return false;
  }

  bool _pay(final Map<String, int> owed, final Map<String, dynamic> json) {
    if (owed.isEmpty) return false;
    final faction = _faction(json, 'Faction');
    if (json['AllFines'] == true || faction == null) {
      owed.clear();
    } else {
      owed.remove(faction);
    }
    return true;
  }

  static Iterable<Map<dynamic, dynamic>> _entries(
    final Map<String, dynamic> json,
  ) {
    final list = json['Jurisdictions'];
    return list is List ? list.whereType<Map<dynamic, dynamic>>() : const [];
  }

  /// Who [json], a `CommitCrime`, is against: its `Jurisdictions` (game 4.5)
  /// or its `Faction`.
  static List<CrimeJurisdiction> _jurisdictions(
    final Map<String, dynamic> json,
  ) {
    if (json['Jurisdictions'] is List) {
      return [
        for (final j in _entries(json))
          if (_faction(j, 'Name') case final name?)
            CrimeJurisdiction(
              name: name,
              power: j['Type'] == 'Power',
              fine: _int(j['Fine']),
              bounty: _int(j['Bounty']),
              confirmed: j['Confirmed'] is bool ? j['Confirmed'] as bool : null,
            ),
      ];
    }
    final faction = _faction(json, 'Faction');
    return [
      if (faction != null)
        CrimeJurisdiction(
          name: faction,
          fine: _int(json['Fine']),
          bounty: _int(json['Bounty']),
        ),
    ];
  }

  static void _add(final Map<String, int> m, final String key, final int n) =>
      m[key] = (m[key] ?? 0) + n;

  /// Takes [amount] off what [m] holds for [faction] - all of it if the
  /// amount is unknown or covers it.
  static void _subtract(
    final Map<String, int> m,
    final String faction,
    final int? amount,
  ) {
    final had = m[faction];
    if (had == null) return;
    if (amount == null || amount >= had) {
      m.remove(faction);
    } else {
      m[faction] = had - amount;
    }
  }

  /// A faction name: localised if the journal has it, never a `$..;` symbol.
  static String? _faction(final Map<dynamic, dynamic> json, final String key) {
    final localised = json['${key}_Localised'];
    if (localised is String && localised.isNotEmpty) return localised;
    final v = json[key];
    if (v is! String || v.isEmpty) return null;
    if (v.startsWith(r'$faction_') && v.endsWith(';')) {
      return v.substring(r'$faction_'.length, v.length - 1);
    }
    return v;
  }

  static int? _int(final Object? v) => v is num ? v.toInt() : null;
}
