/// A crime the player committed, as `CommitCrime` tells.
final class Crime {
  const Crime({
    required this.at,
    required this.type,
    this.faction,
    this.fine,
    this.bounty,
    this.victim,
  });

  final DateTime at;

  /// The game's name of the crime, e.g. `assault`, `murder`, `fireInNoFireZone`.
  final String type;
  final String? faction;
  final int? fine;
  final int? bounty;
  final String? victim;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'type': type,
    'faction': ?faction,
    'fine': ?fine,
    'bounty': ?bounty,
    'victim': ?victim,
  };

  static Crime? tryFromJson(final Object? json) {
    if (json is! Map || json['type'] is! String) return null;
    final at = DateTime.tryParse('${json['at']}');
    if (at == null) return null;
    return Crime(
      at: at,
      type: json['type'] as String,
      faction: json['faction'] is String ? json['faction'] as String : null,
      fine: json['fine'] is int ? json['fine'] as int : null,
      bounty: json['bounty'] is int ? json['bounty'] as int : null,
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
    );
  }
}

/// Folds the journal into a [CrimeSheet]: `Bounty`, `FactionKillBond` and
/// `CapShipBond` earn vouchers, `RedeemVoucher` cashes them (all, or per
/// faction), `Died` loses them. `CommitCrime` adds fines and bounties,
/// `PayFines`, `PayBounties` and `PayLegacyFines` settle them.
///
/// Only what the journal E.D.N.A. reads tells is known: vouchers earned in an
/// earlier session (before the newest log) are not.
class CrimeTracker {
  static const int maxCrimes = 50;

  final Map<String, int> _vouchers = {};
  final Map<String, int> _bonds = {};
  final Map<String, int> _fines = {};
  final Map<String, int> _bounties = {};
  final List<Crime> _crimes = [];

  CrimeSheet get sheet => CrimeSheet(
    bountyVouchers: Map.unmodifiable(_vouchers),
    combatBonds: Map.unmodifiable(_bonds),
    fines: Map.unmodifiable(_fines),
    bountiesOnYou: Map.unmodifiable(_bounties),
    crimes: List.unmodifiable(_crimes),
  );

  void clear() {
    _vouchers.clear();
    _bonds.clear();
    _fines.clear();
    _bounties.clear();
    _crimes.clear();
  }

  /// Takes the journal event [json] into account; returns whether the sheet
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    switch (json['event']) {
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
        final factions = json['Factions'];
        if (factions is List && factions.isNotEmpty) {
          for (final f in factions) {
            if (f is! Map) continue;
            final faction = _faction(f, 'Faction');
            final amount = _int(f['Amount']);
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
          _subtract(target, faction, _int(json['Amount']));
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
        final faction = _faction(json, 'Faction');
        final fine = _int(json['Fine']);
        final bounty = _int(json['Bounty']);
        if (faction != null) {
          if (fine != null) _add(_fines, faction, fine);
          if (bounty != null) _add(_bounties, faction, bounty);
        }
        final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
        if (at != null) {
          _crimes.add(
            Crime(
              at: at,
              type: type,
              faction: faction,
              fine: fine,
              bounty: bounty,
              victim: _faction(json, 'Victim'),
            ),
          );
          if (_crimes.length > maxCrimes) _crimes.removeAt(0);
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

  static void _add(final Map<String, int> m, final String key, final int n) =>
      m[key] = (m[key] ?? 0) + n;

  /// Takes [amount] off the vouchers of [faction] - all of them if the amount
  /// is unknown or covers them.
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
