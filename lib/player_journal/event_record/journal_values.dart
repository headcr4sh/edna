import './journal_fields.dart';

/// Typed entries of lists inside journal events.
///
/// Each one keeps the JSON object it was read from in `json`, so fields this
/// version of E.D.N.A. does not know yet stay available.

/// An amount of one material or micro resource, as listed by `Materials`,
/// `ShipLocker`, `Backpack` and the material rewards of missions.
class MaterialAmount {
  final Map<String, dynamic> json;
  const MaterialAmount(this.json);

  /// The internal name, e.g. `nickel`.
  String? get name => JournalFields(json).string('Name');

  /// The name as the player sees it, falling back to [name].
  String? get nameLocalised => JournalFields(json).localised('Name');

  int? get count => JournalFields(json).integer('Count');

  /// Only set in mission rewards: `Raw`, `Manufactured` or `Encoded`.
  String? get category => JournalFields(json).string('Category');

  static List<MaterialAmount> listOf(final List<Map<String, dynamic>>? json) =>
      [
        for (final entry in json ?? const <Map<String, dynamic>>[])
          MaterialAmount(entry),
      ];
}

/// One jump of the route plotted in the galaxy map, see `NavRoute`.
class NavRouteEntry {
  final Map<String, dynamic> json;
  const NavRouteEntry(this.json);

  String? get starSystem => JournalFields(json).string('StarSystem');
  int? get systemAddress => JournalFields(json).integer('SystemAddress');

  /// The coordinates of the system in light years, `[x, y, z]`; `null` unless
  /// the game wrote three numbers.
  List<double>? get starPos {
    final pos = JournalFields(json).list('StarPos');
    if (pos == null || pos.length != 3 || pos.any((v) => v is! num)) {
      return null;
    }
    return [for (final v in pos) (v as num).toDouble()];
  }

  /// The class of the main star, e.g. `K` or `DA`; decides whether fuel can be
  /// scooped there (`KGBFOAM`).
  String? get starClass => JournalFields(json).string('StarClass');
}

/// A mission as listed at startup by `Missions`.
class MissionSummary {
  final Map<String, dynamic> json;
  const MissionSummary(this.json);

  int? get missionId => JournalFields(json).integer('MissionID');

  /// The internal name, e.g. `Mission_Courier_name`.
  String? get name => JournalFields(json).string('Name');
  bool? get passengerMission => JournalFields(json).boolean('PassengerMission');

  /// Seconds until the mission expires, counted from the event.
  int? get expires => JournalFields(json).integer('Expires');
}

/// A module fitted to the ship, as listed by `Loadout`.
class LoadoutModule {
  final Map<String, dynamic> json;
  const LoadoutModule(this.json);

  String? get slot => JournalFields(json).string('Slot');

  /// The internal name of the module, e.g. `int_engine_size6_class5`.
  String? get item => JournalFields(json).string('Item');
  bool? get on => JournalFields(json).boolean('On');
  int? get priority => JournalFields(json).integer('Priority');

  /// From 0 to 1.
  double? get health => JournalFields(json).decimal('Health');
  int? get value => JournalFields(json).integer('Value');
  int? get ammoInClip => JournalFields(json).integer('AmmoInClip');
  int? get ammoInHopper => JournalFields(json).integer('AmmoInHopper');

  /// The engineering blueprint, grade and modifiers, `null` for a module which
  /// is not engineered. Left as JSON until a feature needs more.
  Map<String, dynamic>? get engineering =>
      JournalFields(json).map('Engineering');
}

/// The reward of one faction for a bounty, see `Bounty`.
class BountyReward {
  final Map<String, dynamic> json;
  const BountyReward(this.json);

  String? get faction => JournalFields(json).string('Faction');
  String? get factionLocalised => JournalFields(json).localised('Faction');
  int? get reward => JournalFields(json).integer('Reward');
}

/// One of the pilots who killed the player in a wing, see `Died`.
class Killer {
  final Map<String, dynamic> json;
  const Killer(this.json);

  String? get name => JournalFields(json).string('Name');
  String? get nameLocalised => JournalFields(json).localised('Name');
  String? get ship => JournalFields(json).string('Ship');
  String? get rank => JournalFields(json).string('Rank');
}
