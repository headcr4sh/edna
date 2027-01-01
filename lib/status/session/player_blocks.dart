import 'package:edna/codex/codex_log.dart' show CodexLog;
import 'package:edna/commander/equipment.dart' show Equipment;
import 'package:edna/commander/statistics_tracker.dart'
    show CareerStatistics, StatisticsTracker;
import 'package:edna/community/community_goals.dart' show CommunityGoal;
import 'package:edna/crime/crime_tracker.dart' show CrimeSheet;
import 'package:edna/earnings/earnings_tracker.dart' show EarningsState;
import 'package:edna/exploration/exploration_tracker.dart'
    show ExplorationState;
import 'package:edna/materials/locker_tracker.dart' show LockerState;
import 'package:edna/materials/material_tracker.dart'
    show MaterialStack, MaterialTracker;
import 'package:edna/mining/mining_tracker.dart' show MiningSession;
import 'package:edna/missions/mission_model.dart' show Mission;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/news/local_news.dart' show LocalNewsState;
import 'package:edna/player_state/player_state.dart'
    show PlayerPart, PlayerState;
import 'package:edna/powerplay/powerplay_tracker.dart' show PowerplayState;
import 'package:edna/ship/ship_model.dart' show ShipLoadout;

/// The parts of the [PlayerState] which are shown as they are: from there
/// where the journal is read, from the server on clients.
class PlayerBlocks {
  final statistics = SharedBlock<CareerStatistics?>(
    'statistics',
    null,
    (v) => v,
    (json) => json is Map ? StatisticsTracker.fromJson(json) : null,
  );

  final ship = SharedBlock<ShipLoadout?>(
    'ship',
    null,
    (v) => v?.toJson(),
    ShipLoadout.tryFromJson,
  );

  final materials = SharedBlock<List<MaterialStack>>(
    'shipMaterials',
    const [],
    (v) => [for (final s in v) s.toJson()],
    MaterialTracker.listFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  final locker = SharedBlock<LockerState>(
    'locker',
    const LockerState(),
    (v) => v.toJson(),
    (json) => LockerState.tryFromJson(json) ?? const LockerState(),
    isEmpty: (v) => v.isEmpty,
  );

  final equipment = SharedBlock<Equipment>(
    'equipment',
    const Equipment(),
    (v) => v.toJson(),
    Equipment.tryFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  final missions = SharedBlock<List<Mission>>(
    'missions',
    const [],
    (v) => [for (final m in v) m.toJson()],
    Mission.listFromJson,
  );

  final exploration = SharedBlock<ExplorationState>(
    'exploration',
    const ExplorationState(),
    (v) => v.toJson(),
    ExplorationState.tryFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  final crime = SharedBlock<CrimeSheet>(
    'crime',
    const CrimeSheet(),
    (v) => v.toJson(),
    (json) => CrimeSheet.tryFromJson(json) ?? const CrimeSheet(),
    isEmpty: (v) => v.isEmpty && v.since == null,
  );

  final powerplay = SharedBlock<PowerplayState>(
    'powerplay',
    const PowerplayState(),
    (v) => v.toJson(),
    PowerplayState.tryFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  final codex = SharedBlock<CodexLog>(
    'codexLog',
    const CodexLog(),
    (v) => v.toJson(),
    CodexLog.tryFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  final news = SharedBlock<LocalNewsState>(
    'localNews',
    const LocalNewsState(),
    (v) => v.toJson(),
    (json) => LocalNewsState.tryFromJson(json) ?? const LocalNewsState(),
    isEmpty: (v) => v.isEmpty,
  );

  final goals = SharedBlock<List<CommunityGoal>>(
    'communityGoals',
    const [],
    (v) => [for (final g in v) g.toJson()],
    CommunityGoal.listFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  final mining = SharedBlock<MiningSession>(
    'mining',
    const MiningSession(),
    (v) => v.toJson(),
    (json) => MiningSession.tryFromJson(json) ?? const MiningSession(),
    isEmpty: (v) => v.isEmpty && v.site == null,
  );

  final earnings = SharedBlock<EarningsState>(
    'earnings',
    const EarningsState(),
    (v) => v.toJson(),
    EarningsState.tryFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  late final List<SharedBlock<Object?>> all = [
    statistics,
    ship,
    materials,
    locker,
    equipment,
    missions,
    exploration,
    crime,
    powerplay,
    codex,
    news,
    goals,
    mining,
    earnings,
  ];

  /// Shows what [part] of [player] says; those shown elsewhere are left out.
  void show(final PlayerPart part, final PlayerState player) {
    switch (part) {
      case PlayerPart.statistics:
        statistics.update(player.statistics.statistics);
      case PlayerPart.ship:
        ship.update(player.ship.ship);
      case PlayerPart.materials:
        materials.update(player.materials.stacks);
      case PlayerPart.locker:
        locker.update(player.locker.state);
      case PlayerPart.equipment:
        equipment.update(player.equipment.state);
      case PlayerPart.missions:
        missions.update(player.missions.missions);
      case PlayerPart.exploration:
        exploration.update(player.exploration.stateSince(player.first));
      case PlayerPart.crime:
        crime.update(player.crime.sheetSince(player.first));
      case PlayerPart.powerplay:
        powerplay.update(player.powerplay.state);
      case PlayerPart.codex:
        codex.update(player.codex.log);
      case PlayerPart.news:
        news.update(player.news.state);
      case PlayerPart.goals:
        goals.update(player.goals.goalsAt(DateTime.now()));
      case PlayerPart.mining:
        mining.update(player.mining.session);
      case PlayerPart.earnings:
        earnings.update(player.earnings.state);
      case PlayerPart.commander ||
          PlayerPart.place ||
          PlayerPart.cargo ||
          PlayerPart.fleet ||
          PlayerPart.factions ||
          PlayerPart.station:
        break;
    }
  }

  void clear() {
    for (final block in all) {
      block.clear();
    }
  }
}
