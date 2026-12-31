import 'package:edna/commander/ranks.dart';
import 'package:edna/frontier/capi_model.dart' show shipTypeName;

import 'package:edna/player_state/state_table.dart';

export 'package:edna/commander/ranks.dart';

/// A rank of the commander and how far it is to the next one.
final class CommanderRank {
  const CommanderRank({required this.kind, required this.rank, this.progress});

  final RankKind kind;

  /// The rank, 0 is the lowest, see [RankKind.names].
  final int rank;

  /// The progress towards the next rank in percent, `null` if not known.
  final int? progress;

  /// The English display name of the rank.
  String get name => kind.nameOf(rank) ?? 'Rank $rank';

  CommanderRank copyWith({final int? rank, final int? progress}) =>
      CommanderRank(
        kind: kind,
        rank: rank ?? this.rank,
        progress: progress ?? this.progress,
      );

  Map<String, Object?> toJson() => {
    'rank': rank,
    if (progress != null) 'progress': progress,
  };
}

/// The ship the commander flies, as `LoadGame` and `Loadout` tell.
final class CommanderShip {
  const CommanderShip({
    required this.type,
    this.typeName,
    this.id,
    this.name,
    this.ident,
    this.fuelLevel,
    this.fuelCapacity,
  });

  /// The ship type of the journal, e.g. `cobramkv`.
  final String type;

  /// The localised name of the type, if the journal gave one.
  final String? typeName;
  final int? id;

  /// The name the commander gave the ship.
  final String? name;
  final String? ident;

  /// Tons of fuel in the main tank.
  final double? fuelLevel;
  final double? fuelCapacity;

  /// The localised ship type name, or the name for its journal identifier.
  String get displayType {
    final localised = typeName;
    if (localised != null &&
        localised.isNotEmpty &&
        !localised.startsWith(r'$')) {
      return localised;
    }
    return shipTypeName(type);
  }

  CommanderShip copyWith({
    final String? name,
    final String? ident,
    final double? fuelLevel,
    final double? fuelCapacity,
  }) => CommanderShip(
    type: type,
    typeName: typeName,
    id: id,
    name: name ?? this.name,
    ident: ident ?? this.ident,
    fuelLevel: fuelLevel ?? this.fuelLevel,
    fuelCapacity: fuelCapacity ?? this.fuelCapacity,
  );

  Map<String, Object?> toJson() => {
    'type': type,
    if (typeName != null) 'typeName': typeName,
    if (id != null) 'id': id,
    if (name != null) 'name': name,
    if (ident != null) 'ident': ident,
    if (fuelLevel != null) 'fuelLevel': fuelLevel,
    if (fuelCapacity != null) 'fuelCapacity': fuelCapacity,
  };

  static CommanderShip? tryFromJson(final Object? json) {
    if (json is! Map || json['type'] is! String) return null;
    return CommanderShip(
      type: json['type'] as String,
      typeName: _string(json['typeName']),
      id: _int(json['id']),
      name: _string(json['name']),
      ident: _string(json['ident']),
      fuelLevel: _double(json['fuelLevel']),
      fuelCapacity: _double(json['fuelCapacity']),
    );
  }
}

/// The power the commander is pledged to, see the `Powerplay` event.
final class PowerplayPledge {
  const PowerplayPledge({
    required this.power,
    this.rank,
    this.merits,
    this.timePledged,
  });

  /// The name of the power, e.g. `Aisling Duval`.
  final String power;
  final int? rank;
  final int? merits;
  final Duration? timePledged;

  PowerplayPledge copyWith({final int? rank, final int? merits}) =>
      PowerplayPledge(
        power: power,
        rank: rank ?? this.rank,
        merits: merits ?? this.merits,
        timePledged: timePledged,
      );

  Map<String, Object?> toJson() => {
    'power': power,
    if (rank != null) 'rank': rank,
    if (merits != null) 'merits': merits,
    if (timePledged != null) 'timePledged': timePledged!.inSeconds,
  };

  static PowerplayPledge? tryFromJson(final Object? json) {
    if (json is! Map || json['power'] is! String) return null;
    final pledged = _int(json['timePledged']);
    return PowerplayPledge(
      power: json['power'] as String,
      rank: _int(json['rank']),
      merits: _int(json['merits']),
      timePledged: pledged == null ? null : Duration(seconds: pledged),
    );
  }
}

/// The squadron the commander is a member of.
final class Squadron {
  const Squadron({required this.name, this.id, this.rank, this.rankName});

  final String name;
  final int? id;

  /// The rank within the squadron, 0 is the lowest.
  final int? rank;

  /// The name of [rank] as the squadron calls it, if the journal told.
  final String? rankName;

  Map<String, Object?> toJson() => {
    'name': name,
    if (id != null) 'id': id,
    if (rank != null) 'rank': rank,
    if (rankName != null) 'rankName': rankName,
  };

  static Squadron? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    return Squadron(
      name: json['name'] as String,
      id: _int(json['id']),
      rank: _int(json['rank']),
      rankName: _string(json['rankName']),
    );
  }
}

/// How far the commander came with one engineer.
final class EngineerStanding {
  const EngineerStanding({
    required this.name,
    required this.stage,
    this.id,
    this.rank,
    this.rankProgress,
  });

  final String name;
  final int? id;
  final EngineerStage stage;

  /// The grade of modifications the engineer offers the commander (1 to 5).
  final int? rank;

  /// The progress towards the next [rank] in percent.
  final int? rankProgress;

  Map<String, Object?> toJson() => {
    'name': name,
    'stage': stage.name,
    if (id != null) 'id': id,
    if (rank != null) 'rank': rank,
    if (rankProgress != null) 'rankProgress': rankProgress,
  };

  static EngineerStanding? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    final stage = EngineerStage.values.asNameMap()[json['stage']];
    if (stage == null) return null;
    return EngineerStanding(
      name: json['name'] as String,
      stage: stage,
      id: _int(json['id']),
      rank: _int(json['rank']),
      rankProgress: _int(json['rankProgress']),
    );
  }
}

/// The commander, like EDDI's `Commander`: who they are, what they have and
/// where they stand, folded from the journal by [CommanderTracker].
final class Commander {
  const Commander({
    this.name,
    this.fid,
    this.gameMode,
    this.group,
    this.credits,
    this.loan,
    this.wealth,
    this.ship,
    this.ranks = const {},
    this.reputation = const {},
    this.powerplay,
    this.squadron,
    this.engineers = const [],
  });

  final String? name;

  /// The Frontier ID, e.g. `F1234567`.
  final String? fid;

  /// `Open`, `Solo` or `Group`.
  final String? gameMode;

  /// The private group, if the [gameMode] is `Group`.
  final String? group;

  /// The credits as of the last `LoadGame`, kept up to date with the events
  /// that tell what something cost or paid.
  final int? credits;
  final int? loan;

  /// The total assets, from `Statistics` (`Bank_Account.Current_Wealth`).
  final int? wealth;
  final CommanderShip? ship;
  final Map<RankKind, CommanderRank> ranks;

  /// The reputation with the superpowers, from -100 to +100.
  final Map<Superpower, double> reputation;
  final PowerplayPledge? powerplay;
  final Squadron? squadron;

  /// The engineers the commander knows of, by name.
  final List<EngineerStanding> engineers;

  /// The engineers whose workshop the commander may use.
  int get unlockedEngineers =>
      engineers.where((e) => e.stage == EngineerStage.unlocked).length;

  /// The engineers the commander was invited by (but has not unlocked yet).
  int get invitedEngineers => engineers
      .where(
        (e) =>
            e.stage == EngineerStage.invited ||
            e.stage == EngineerStage.acquainted,
      )
      .length;

  Map<String, Object?> toJson() => {
    if (name != null) 'name': name,
    if (fid != null) 'fid': fid,
    if (gameMode != null) 'gameMode': gameMode,
    if (group != null) 'group': group,
    if (credits != null) 'credits': credits,
    if (loan != null) 'loan': loan,
    if (wealth != null) 'wealth': wealth,
    if (ship != null) 'ship': ship!.toJson(),
    if (ranks.isNotEmpty)
      'ranks': {for (final r in ranks.values) r.kind.name: r.toJson()},
    if (reputation.isNotEmpty)
      'reputation': {for (final e in reputation.entries) e.key.name: e.value},
    if (powerplay != null) 'powerplay': powerplay!.toJson(),
    if (squadron != null) 'squadron': squadron!.toJson(),
    if (engineers.isNotEmpty)
      'engineers': [for (final e in engineers) e.toJson()],
  };

  static Commander? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final ranks = json['ranks'];
    final reputation = json['reputation'];
    final engineers = json['engineers'];
    final kinds = RankKind.values.asNameMap();
    final powers = Superpower.values.asNameMap();
    return Commander(
      name: _string(json['name']),
      fid: _string(json['fid']),
      gameMode: _string(json['gameMode']),
      group: _string(json['group']),
      credits: _int(json['credits']),
      loan: _int(json['loan']),
      wealth: _int(json['wealth']),
      ship: CommanderShip.tryFromJson(json['ship']),
      ranks: {
        if (ranks is Map)
          for (final e in ranks.entries)
            if (kinds[e.key] case final kind?)
              if (e.value is Map && _int((e.value as Map)['rank']) != null)
                kind: CommanderRank(
                  kind: kind,
                  rank: _int((e.value as Map)['rank'])!,
                  progress: _int((e.value as Map)['progress']),
                ),
      },
      reputation: {
        if (reputation is Map)
          for (final e in reputation.entries) ?powers[e.key]: ?_double(e.value),
      },
      powerplay: PowerplayPledge.tryFromJson(json['powerplay']),
      squadron: Squadron.tryFromJson(json['squadron']),
      engineers: [
        if (engineers is List)
          for (final e in engineers) ?EngineerStanding.tryFromJson(e),
      ],
    );
  }
}

/// What the journal says about the commander, like EDDI's commander-related
/// monitors: `Commander`, `NewCommander` and `LoadGame` name them and tell
/// the credits, the ship and the game mode; `Rank`, `Progress` and
/// `Promotion` the ranks; `Reputation` the standing with the superpowers;
/// `Powerplay` and the `Powerplay…` events the pledge; `SquadronStartup` and
/// the squadron events the squadron; `EngineerProgress` the engineers and
/// `Statistics` the wealth. Many events which cost or pay credits keep the
/// credits up to date between two `LoadGame`s, see [creditChange].
///
/// Reads the raw journal documents, so that it does not depend on the parsed
/// records.
class CommanderTracker {
  /// The name and the Frontier ID are in the table `commander`.
  static const tables = [
    StateTable('commander_state', {
      'gameMode': 'game_mode TEXT',
      'group': 'player_group TEXT',
      'credits': 'credits INTEGER',
      'loan': 'loan INTEGER',
      'wealth': 'wealth INTEGER',
      'ship.type': 'ship_type TEXT',
      'ship.typeName': 'ship_type_name TEXT',
      'ship.id': 'ship_id INTEGER',
      'ship.name': 'ship_name TEXT',
      'ship.ident': 'ship_ident TEXT',
      'ship.fuelLevel': 'fuel_level REAL',
      'ship.fuelCapacity': 'fuel_capacity REAL',
      'powerplay.power': 'power TEXT',
      'powerplay.rank': 'power_rank INTEGER',
      'powerplay.merits': 'power_merits INTEGER',
      'powerplay.timePledged': 'power_seconds INTEGER',
      'squadron.name': 'squadron TEXT',
      'squadron.id': 'squadron_id INTEGER',
      'squadron.rank': 'squadron_rank INTEGER',
      'squadron.rankName': 'squadron_rank_name TEXT',
    }),
    StateTable(
      'commander_rank',
      {
        '#': 'kind TEXT',
        'rank': 'rank INTEGER',
        'progress': 'progress INTEGER',
      },
      at: 'ranks',
      index: 'position',
    ),
    StateTable(
      'commander_reputation',
      {'#': 'superpower TEXT', '': 'reputation REAL'},
      at: 'reputation',
      index: 'position',
    ),
    StateTable(
      'commander_engineer',
      {
        'name': 'name TEXT',
        'stage': 'stage TEXT',
        'id': 'engineer_id INTEGER',
        'rank': 'rank INTEGER',
        'rankProgress': 'rank_progress INTEGER',
      },
      at: 'engineers',
      index: 'position',
    ),
  ];

  static const events = {
    'Commander',
    'NewCommander',
    'LoadGame',
    'Loadout',
    'ShipyardSwap',
    'ShipyardNew',
    'SetUserShipName',
    'FuelScoop',
    'Rank',
    'Progress',
    'Promotion',
    'Reputation',
    'Powerplay',
    'PowerplayJoin',
    'PowerplayDefect',
    'PowerplayLeave',
    'PowerplayRank',
    'PowerplayMerits',
    'SquadronStartup',
    'JoinedSquadron',
    'SquadronCreated',
    'LeftSquadron',
    'KickedFromSquadron',
    'DisbandedSquadron',
    'SquadronPromotion',
    'SquadronDemotion',
    'EngineerProgress',
    'Statistics',
    'CarrierBankTransfer',
    ...creditEvents,
  };

  /// Goes on from the [json] of the [commander] with this [name] and [fid].
  void restore(final Object? json, {final String? name, final String? fid}) {
    final saved = Commander.tryFromJson(json);
    clear();
    if (saved == null) return;
    _known = name != null || fid != null;
    _name = name;
    _fid = fid;
    _gameMode = saved.gameMode;
    _group = saved.group;
    _credits = saved.credits;
    _loan = saved.loan;
    _wealth = saved.wealth;
    _ship = saved.ship;
    _ranks.addAll(saved.ranks);
    _reputation.addAll(saved.reputation);
    _powerplay = saved.powerplay;
    _squadron = saved.squadron;
    for (final engineer in saved.engineers) {
      _engineers[engineer.name] = engineer;
    }
  }

  String? _name;
  String? _fid;
  String? _gameMode;
  String? _group;
  int? _credits;
  int? _loan;
  int? _wealth;
  CommanderShip? _ship;
  final Map<RankKind, CommanderRank> _ranks = {};
  final Map<Superpower, double> _reputation = {};
  PowerplayPledge? _powerplay;
  Squadron? _squadron;
  final Map<String, EngineerStanding> _engineers = {};
  bool _known = false;

  /// What is known about the commander, `null` before the journal told
  /// anything.
  Commander? get commander {
    if (!_known) return null;
    final engineers = _engineers.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Commander(
      name: _name,
      fid: _fid,
      gameMode: _gameMode,
      group: _group,
      credits: _credits,
      loan: _loan,
      wealth: _wealth,
      ship: _ship,
      ranks: Map.unmodifiable({
        for (final kind in RankKind.values) kind: ?_ranks[kind],
      }),
      reputation: Map.unmodifiable({
        for (final power in Superpower.values) power: ?_reputation[power],
      }),
      powerplay: _powerplay,
      squadron: _squadron,
      engineers: List.unmodifiable(engineers),
    );
  }

  /// Takes the journal event [json] into account; returns whether it told
  /// something about the commander.
  bool apply(final Map<String, dynamic> json) {
    final changed = _apply(json);
    if (changed) _known = true;
    return changed;
  }

  bool _apply(final Map<String, dynamic> json) {
    final event = json['event'];
    switch (event) {
      case 'Commander':
      case 'NewCommander':
        _identify(_string(json['Name']), _string(json['FID']));
        return true;
      case 'LoadGame':
        _identify(_string(json['Commander']), _string(json['FID']));
        _gameMode = _string(json['GameMode']) ?? _gameMode;
        _group = _gameMode == 'Group' ? _string(json['Group']) : null;
        _credits = _int(json['Credits']) ?? _credits;
        _loan = _int(json['Loan']) ?? _loan;
        final type = _string(json['Ship']);
        // On foot, Odyssey names the suit instead of a ship.
        if (type != null && !type.toLowerCase().contains('suit')) {
          _ship = CommanderShip(
            type: type,
            typeName: _string(json['Ship_Localised']),
            id: _int(json['ShipID']),
            name: _trimmed(json['ShipName']),
            ident: _trimmed(json['ShipIdent']),
            fuelLevel: _double(json['FuelLevel']),
            fuelCapacity: _double(json['FuelCapacity']),
          );
        }
        return true;
      case 'Loadout':
        final type = _string(json['Ship']);
        if (type == null) return false;
        final fuel = json['FuelCapacity'];
        final capacity = fuel is Map ? _double(fuel['Main']) : _double(fuel);
        final id = _int(json['ShipID']);
        final same = _ship != null && _ship!.type == type && _ship!.id == id;
        _ship = CommanderShip(
          type: type,
          typeName: same ? _ship!.typeName : _string(json['Ship_Localised']),
          id: id,
          name: _trimmed(json['ShipName']),
          ident: _trimmed(json['ShipIdent']),
          fuelLevel: same ? _ship!.fuelLevel : null,
          fuelCapacity: capacity,
        );
        return true;
      case 'ShipyardSwap':
      case 'ShipyardNew':
        final type = _string(json['ShipType']);
        if (type == null) return false;
        _ship = CommanderShip(
          type: type,
          typeName: _string(json['ShipType_Localised']),
          id: _int(json['ShipID']) ?? _int(json['NewShipID']),
        );
        _applyCredits(json);
        return true;
      case 'SetUserShipName':
        if (_ship == null || _int(json['ShipID']) != _ship!.id) return false;
        final ship = _ship!;
        _ship = CommanderShip(
          type: ship.type,
          typeName: ship.typeName,
          id: ship.id,
          name: _trimmed(json['UserShipName']),
          ident: _trimmed(json['UserShipId']),
          fuelLevel: ship.fuelLevel,
          fuelCapacity: ship.fuelCapacity,
        );
        return true;
      case 'FuelScoop':
        final total = _double(json['Total']);
        if (total == null || _ship == null) return false;
        _ship = _ship!.copyWith(fuelLevel: total);
        return true;
      case 'RefuelAll':
        final paid = _applyCredits(json);
        if (_ship?.fuelCapacity case final capacity?) {
          _ship = _ship!.copyWith(fuelLevel: capacity);
          return true;
        }
        return paid;
      case 'RefuelPartial':
        final paid = _applyCredits(json);
        final amount = _double(json['Amount']);
        if (_ship?.fuelLevel case final level? when amount != null) {
          final capacity = _ship!.fuelCapacity;
          final filled = level + amount;
          _ship = _ship!.copyWith(
            fuelLevel: capacity == null || filled < capacity
                ? filled
                : capacity,
          );
          return true;
        }
        return paid;
      case 'Rank':
      case 'Progress':
      case 'Promotion':
        var any = false;
        for (final entry in json.entries) {
          final kind = RankKind.fromJournalKey(entry.key);
          final value = _int(entry.value);
          if (kind == null || value == null) continue;
          any = true;
          final current = _ranks[kind];
          _ranks[kind] = switch (event) {
            'Rank' =>
              current?.copyWith(rank: value) ??
                  CommanderRank(kind: kind, rank: value),
            'Progress' =>
              current?.copyWith(progress: value) ??
                  CommanderRank(kind: kind, rank: 0, progress: value),
            // A promotion starts the way to the next rank anew.
            _ => CommanderRank(kind: kind, rank: value, progress: 0),
          };
        }
        return any;
      case 'Reputation':
        var any = false;
        for (final power in Superpower.values) {
          final value = _double(json[power.journalKey]);
          if (value == null) continue;
          _reputation[power] = value;
          any = true;
        }
        return any;
      case 'Powerplay':
        final power = _string(json['Power']);
        if (power == null) return false;
        final pledged = _int(json['TimePledged']);
        _powerplay = PowerplayPledge(
          power: power,
          rank: _int(json['Rank']),
          merits: _int(json['Merits']),
          timePledged: pledged == null ? null : Duration(seconds: pledged),
        );
        return true;
      case 'PowerplayJoin':
        final power = _string(json['Power']);
        if (power == null) return false;
        _powerplay = PowerplayPledge(
          power: power,
          rank: 1,
          merits: 0,
          timePledged: Duration.zero,
        );
        return true;
      case 'PowerplayDefect':
        final power = _string(json['ToPower']);
        if (power == null) return false;
        _powerplay = PowerplayPledge(power: power, rank: 1, merits: 0);
        return true;
      case 'PowerplayLeave':
        _powerplay = null;
        return true;
      case 'PowerplayRank':
        final rank = _int(json['Rank']);
        if (rank == null) return false;
        _powerplay = (_powerplay ?? _pledgeOf(json))?.copyWith(rank: rank);
        return _powerplay != null;
      case 'PowerplayMerits':
        final total = _int(json['TotalMerits']);
        if (total == null) return false;
        _powerplay = (_powerplay ?? _pledgeOf(json))?.copyWith(merits: total);
        return _powerplay != null;
      case 'SquadronStartup':
        final name = _string(json['SquadronName']);
        if (name == null) return false;
        _squadron = Squadron(
          name: name,
          id: _int(json['SquadronID']),
          rank: _int(json['CurrentRank']),
          rankName:
              _string(json['CurrentRankName_Localised']) ??
              _string(json['CurrentRankName']),
        );
        return true;
      case 'JoinedSquadron':
      case 'SquadronCreated':
        final name = _string(json['SquadronName']);
        if (name == null) return false;
        _squadron = Squadron(
          name: name,
          id: _int(json['SquadronID']),
          rank: event == 'JoinedSquadron' ? 0 : null,
        );
        return true;
      case 'LeftSquadron':
      case 'KickedFromSquadron':
      case 'DisbandedSquadron':
        _squadron = null;
        return true;
      case 'SquadronPromotion':
      case 'SquadronDemotion':
        final name = _string(json['SquadronName']) ?? _squadron?.name;
        final rank = _int(json['NewRank']);
        if (name == null || rank == null) return false;
        _squadron = Squadron(
          name: name,
          id: _int(json['SquadronID']) ?? _squadron?.id,
          rank: rank,
          rankName:
              _string(json['NewRankName_Localised']) ??
              _string(json['NewRankName']),
        );
        return true;
      case 'EngineerProgress':
        final all = json['Engineers'];
        if (all is List) {
          _engineers.clear();
          for (final e in all) {
            if (e is Map) _applyEngineer(e);
          }
          return true;
        }
        return _applyEngineer(json);
      case 'Statistics':
        final bank = json['Bank_Account'];
        final wealth = bank is Map ? _int(bank['Current_Wealth']) : null;
        if (wealth == null) return false;
        _wealth = wealth;
        return true;
      case 'CarrierBankTransfer':
        final balance = _int(json['PlayerBalance']);
        if (balance == null) return false;
        _credits = balance;
        return true;
    }
    return _applyCredits(json);
  }

  /// Changes the credits by what [json] says was paid or earned.
  bool _applyCredits(final Map<String, dynamic> json) {
    final change = creditChange(json);
    if (change == null || _credits == null) return false;
    if (change == 0) return false;
    _credits = _credits! + change;
    return true;
  }

  static PowerplayPledge? _pledgeOf(final Map<String, dynamic> json) {
    final power = _string(json['Power']);
    return power == null ? null : PowerplayPledge(power: power);
  }

  bool _applyEngineer(final Map<dynamic, dynamic> json) {
    final name = _string(json['Engineer']);
    if (name == null) return false;
    final known = _engineers[name];
    final stage = EngineerStage.fromJournal(json['Progress']) ?? known?.stage;
    if (stage == null) return false;
    _engineers[name] = EngineerStanding(
      name: name,
      stage: stage,
      id: _int(json['EngineerID']) ?? known?.id,
      rank: _int(json['Rank']) ?? known?.rank,
      rankProgress: _int(json['RankProgress']) ?? known?.rankProgress,
    );
    return true;
  }

  /// Another commander than the one known so far starts afresh.
  void _identify(final String? name, final String? fid) {
    if (fid != null && _fid != null && fid != _fid) clear();
    _name = name ?? _name;
    _fid = fid ?? _fid;
  }

  void clear() {
    _name = null;
    _fid = null;
    _gameMode = null;
    _group = null;
    _credits = null;
    _loan = null;
    _wealth = null;
    _ship = null;
    _ranks.clear();
    _reputation.clear();
    _powerplay = null;
    _squadron = null;
    _engineers.clear();
    _known = false;
  }
}

/// The events which cost or pay credits, see [creditChange].
const creditEvents = {
  'BookDropship',
  'BookTaxi',
  'BuyAmmo',
  'BuyDrones',
  'BuyExplorationData',
  'BuyMicroResources',
  'BuySuit',
  'BuyTradeData',
  'BuyWeapon',
  'CancelDropship',
  'CancelTaxi',
  'CarrierBuy',
  'CommunityGoalReward',
  'CrewHire',
  'FetchRemoteModule',
  'MarketBuy',
  'MarketSell',
  'MissionCompleted',
  'ModuleBuy',
  'ModuleRetrieve',
  'ModuleSell',
  'ModuleSellRemote',
  'ModuleStore',
  'MultiSellExplorationData',
  'NpcCrewPaidWage',
  'PayBounties',
  'PayFines',
  'PayLegacyFines',
  'PowerplayFastTrack',
  'PowerplaySalary',
  'RedeemVoucher',
  'RefuelAll',
  'RefuelPartial',
  'Repair',
  'RepairAll',
  'RestockVehicle',
  'Resurrect',
  'SearchAndRescue',
  'SellDrones',
  'SellExplorationData',
  'SellMicroResources',
  'SellOrganicData',
  'SellShipOnRebuy',
  'SellSuit',
  'SellWeapon',
  'ShipyardBuy',
  'ShipyardSell',
  'ShipyardTransfer',
  'UpgradeSuit',
  'UpgradeWeapon',
};

/// What the journal event [json] made the credits of the commander change
/// by, `null` if it does not tell about credits.
int? creditChange(final Map<String, dynamic> json) {
  int? minus(final String field) =>
      _int(json[field]) == null ? null : -_int(json[field])!;
  int? plus(final String field) => _int(json[field]);
  switch (json['event']) {
    case 'MarketBuy':
    case 'BuyDrones':
      return minus('TotalCost');
    case 'MarketSell':
    case 'SellDrones':
      return plus('TotalSale');
    case 'BuyAmmo':
    case 'RefuelAll':
    case 'RefuelPartial':
    case 'Repair':
    case 'RepairAll':
    case 'RestockVehicle':
    case 'BuyExplorationData':
    case 'BuyTradeData':
    case 'Resurrect':
    case 'PowerplayFastTrack':
    case 'CrewHire':
    case 'ModuleRetrieve':
    case 'ModuleStore':
    case 'UpgradeSuit':
    case 'UpgradeWeapon':
    case 'BookTaxi':
    case 'BookDropship':
      return minus('Cost');
    case 'FetchRemoteModule':
      return minus('TransferCost');
    case 'ShipyardTransfer':
      return minus('TransferPrice');
    case 'PayFines':
    case 'PayBounties':
    case 'PayLegacyFines':
    case 'NpcCrewPaidWage':
      return minus('Amount');
    case 'CarrierBuy':
    case 'BuySuit':
    case 'BuyWeapon':
      return minus('Price');
    case 'BuyMicroResources':
      return minus('TotalCost') ?? minus('Price');
    case 'SellSuit':
    case 'SellWeapon':
    case 'SellMicroResources':
      return plus('Price');
    case 'ModuleBuy':
      final buy = _int(json['BuyPrice']);
      return buy == null ? null : (_int(json['SellPrice']) ?? 0) - buy;
    case 'ModuleSell':
    case 'ModuleSellRemote':
      return plus('SellPrice');
    case 'ShipyardBuy':
      final buy = _int(json['ShipPrice']);
      return buy == null ? null : (_int(json['SellPrice']) ?? 0) - buy;
    case 'ShipyardSell':
    case 'SellShipOnRebuy':
      return plus('ShipPrice');
    case 'RedeemVoucher':
    case 'PowerplaySalary':
      return plus('Amount');
    case 'MissionCompleted':
      final reward = _int(json['Reward']);
      final donated = _int(json['Donated']);
      if (reward == null && donated == null) return null;
      return (reward ?? 0) - (donated ?? 0);
    case 'CommunityGoalReward':
    case 'SearchAndRescue':
      return plus('Reward');
    case 'SellExplorationData':
    case 'MultiSellExplorationData':
      return plus('TotalEarnings');
    case 'SellOrganicData':
      final data = json['BioData'];
      if (data is! List) return null;
      var sum = 0;
      for (final d in data) {
        if (d is Map) sum += (_int(d['Value']) ?? 0) + (_int(d['Bonus']) ?? 0);
      }
      return sum;
    case 'CancelTaxi':
    case 'CancelDropship':
      return plus('Refund');
  }
  return null;
}

String? _string(final Object? value) => value is String ? value : null;

String? _trimmed(final Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _int(final Object? value) => value is num ? value.toInt() : null;

double? _double(final Object? value) => value is num ? value.toDouble() : null;
