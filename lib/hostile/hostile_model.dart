/// What happened between the player and another commander that tells whether
/// the other one is hostile. Only what the journal says; nothing is shared
/// with anybody.
enum EncounterKind {
  /// They destroyed the player's ship (`Died`, the killer a commander).
  killedYou,

  /// They pulled the player out of supercruise (`Interdicted`, `IsPlayer`).
  interdictedYou,

  /// The game recorded a crime of theirs against the player (`CrimeVictim`).
  crimeAgainstYou,

  /// The player attacked them first: a crime against them (`CommitCrime`) or
  /// a kill (`PVPKill`). What they did right after is self-defence.
  youProvoked,
}

/// One [EncounterKind] with the commander [name] at [at].
final class Encounter {
  const Encounter({
    required this.name,
    required this.at,
    required this.kind,
    this.system,
    this.detail,
  });

  final String name;
  final DateTime at;
  final EncounterKind kind;

  /// The star system it happened in.
  final String? system;

  /// The ship they flew or the crime the game names.
  final String? detail;

  String get key => commanderKey(name);
}

/// Why E.D.N.A. counts a commander as hostile. Every reason needs more than
/// one thing to have happened, so that an accident does not mark anybody.
enum HostileReason {
  /// They destroyed the player's ship and the game recorded it as a crime.
  killedUnlawfully,

  /// They interdicted the player and then destroyed their ship.
  interdictedAndKilled,

  /// They destroyed the player's ship on separate occasions.
  repeatedKills,

  /// The game recorded crimes of theirs against the player on separate
  /// occasions.
  repeatedAttacks,
}

/// What a client may ask its server to do about hostile commanders.
enum HostileOp {
  /// Param `name`: no longer count them as hostile.
  clear,

  /// No longer count anybody as hostile.
  clearAll,

  /// Param `name`: no longer list them as a friend, see [Friend].
  forgetFriend,
}

/// How commanders are told apart: the game does not care about case.
String commanderKey(final String name) => name.trim().toLowerCase();

/// The rules which make a commander hostile, see [HostileReason].
abstract final class HostileRules {
  /// What belongs to one encounter: an interdiction and the kill after it, a
  /// kill and the crime the game records for it.
  static const Duration encounter = Duration(minutes: 15);

  /// How long an attack of the player excuses what the other one does.
  static const Duration provocation = Duration(minutes: 30);

  /// How far apart two occasions are at least.
  static const Duration separate = Duration(hours: 1);

  /// Why [encounters] (of one commander) make them hostile, with the time
  /// from which on; `null` if they do not. Encounters up to [clearedAt] - when
  /// the player cleared the commander - do not count.
  static (HostileReason, DateTime)? judge(
    final Iterable<Encounter> encounters, {
    final DateTime? clearedAt,
  }) {
    final all = [
      for (final e in encounters)
        if (clearedAt == null || e.at.isAfter(clearedAt)) e,
    ]..sort((a, b) => a.at.compareTo(b.at));
    final provoked = [
      for (final e in all)
        if (e.kind == EncounterKind.youProvoked) e.at,
    ];
    bool excused(final DateTime at) =>
        provoked.any((p) => !p.isAfter(at) && at.difference(p) <= provocation);
    List<DateTime> of(final EncounterKind kind) => [
      for (final e in all)
        if (e.kind == kind && !excused(e.at)) e.at,
    ];
    final kills = of(EncounterKind.killedYou);
    final crimes = of(EncounterKind.crimeAgainstYou);
    final interdictions = of(EncounterKind.interdictedYou);

    final found = <(HostileReason, DateTime)>[];
    for (final k in kills) {
      if (crimes.any((c) => c.difference(k).abs() <= encounter)) {
        found.add((HostileReason.killedUnlawfully, k));
      }
      if (interdictions.any(
        (i) => !i.isAfter(k) && k.difference(i) <= encounter,
      )) {
        found.add((HostileReason.interdictedAndKilled, k));
      }
    }
    if (_second(kills) case final at?) {
      found.add((HostileReason.repeatedKills, at));
    }
    if (_second(crimes) case final at?) {
      found.add((HostileReason.repeatedAttacks, at));
    }
    if (found.isEmpty) return null;
    found.sort((a, b) => a.$2.compareTo(b.$2));
    return found.first;
  }

  /// The first of [times] (sorted) which is at least [separate] after an
  /// earlier one.
  static DateTime? _second(final List<DateTime> times) {
    for (var i = 1; i < times.length; i++) {
      if (times[i].difference(times.first) >= separate) return times[i];
    }
    return null;
  }
}

/// A commander E.D.N.A. counts as hostile.
final class HostileCommander {
  const HostileCommander({
    required this.name,
    required this.reason,
    required this.since,
    this.lastSeen,
    this.lastSystem,
    this.ship,
  });

  final String name;
  final HostileReason reason;

  /// When the last of the things which made them hostile happened.
  final DateTime since;

  /// When and where the player last met them.
  final DateTime? lastSeen;
  final String? lastSystem;

  /// The ship they flew then.
  final String? ship;

  Map<String, Object?> toJson() => {
    'name': name,
    'reason': reason.name,
    'since': since.toUtc().toIso8601String(),
    'lastSeen': ?lastSeen?.toUtc().toIso8601String(),
    'lastSystem': ?lastSystem,
    'ship': ?ship,
  };

  static HostileCommander? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    final reason = HostileReason.values.asNameMap()[json['reason']];
    final since = DateTime.tryParse('${json['since']}');
    if (reason == null || since == null) return null;
    return HostileCommander(
      name: json['name'] as String,
      reason: reason,
      since: since,
      lastSeen: DateTime.tryParse('${json['lastSeen']}'),
      lastSystem: json['lastSystem'] is String
          ? json['lastSystem'] as String
          : null,
      ship: json['ship'] is String ? json['ship'] as String : null,
    );
  }
}

/// A commander noticed in the system the player is in now: targeted, writing
/// in the local chat, interdicting or attacking.
final class NearbyCommander {
  const NearbyCommander({
    required this.name,
    required this.seen,
    this.ship,
    this.rank,
  });

  final String name;

  /// When they were last noticed.
  final DateTime seen;

  /// Their ship and combat rank, as the game told in this system.
  final String? ship;
  final String? rank;

  Map<String, Object?> toJson() => {
    'name': name,
    'seen': seen.toUtc().toIso8601String(),
    'ship': ?ship,
    'rank': ?rank,
  };

  static NearbyCommander? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    final seen = DateTime.tryParse('${json['seen']}');
    if (seen == null) return null;
    return NearbyCommander(
      name: json['name'] as String,
      seen: seen,
      ship: json['ship'] is String ? json['ship'] as String : null,
      rank: json['rank'] is String ? json['rank'] as String : null,
    );
  }
}

/// What the journal's `Friends` event last told of a friend.
enum FriendStatus {
  /// Online in this session of the game.
  online,

  /// Went offline in this session.
  offline,

  /// A friend request, sent or received: the journal does not tell which.
  requested,

  /// Known from an earlier session; the game has not told about them since.
  unknown,
}

/// A friend of the player in the game, as the journal's `Friends` events tell:
/// the game reports friends who are online when the player logs in and those
/// who come and go, never the whole list.
final class Friend {
  const Friend({required this.name, required this.status, required this.at});

  final String name;
  final FriendStatus status;

  /// When the game told [status].
  final DateTime at;

  Map<String, Object?> toJson() => {
    'name': name,
    'status': status.name,
    'at': at.toUtc().toIso8601String(),
  };

  static Friend? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    final status = FriendStatus.values.asNameMap()[json['status']];
    final at = DateTime.tryParse('${json['at']}');
    if (status == null || at == null) return null;
    return Friend(name: json['name'] as String, status: status, at: at);
  }
}

/// The hostile commanders, the friends, and the commanders noticed in the
/// system the player is in now.
final class HostileReport {
  const HostileReport({
    this.hostiles = const [],
    this.nearby = const [],
    this.friends = const [],
  });

  /// Newest first.
  final List<HostileCommander> hostiles;

  /// The commanders noticed in the current system, the latest first.
  final List<NearbyCommander> nearby;

  /// Online first, then friend requests, then the others; by name.
  final List<Friend> friends;

  /// How long a commander noticed counts as still being there.
  static const Duration inRangeFor = Duration(minutes: 10);

  bool get isEmpty => hostiles.isEmpty && nearby.isEmpty && friends.isEmpty;

  HostileCommander? hostile(final String name) {
    final key = commanderKey(name);
    for (final h in hostiles) {
      if (commanderKey(h.name) == key) return h;
    }
    return null;
  }

  /// The hostile commanders noticed in the current system lately.
  List<HostileCommander> inRange(final DateTime now) {
    final seen = {for (final n in nearby) commanderKey(n.name): n.seen};
    return [
      for (final h in hostiles)
        if (seen[commanderKey(h.name)] case final at?
            when now.difference(at) < inRangeFor)
          h,
    ];
  }

  Map<String, Object?> toJson() => {
    'hostiles': [for (final h in hostiles) h.toJson()],
    'around': [for (final n in nearby) n.toJson()],
    'friends': [for (final f in friends) f.toJson()],
    // As older versions read it: when, by [commanderKey].
    'nearby': {
      for (final n in nearby)
        commanderKey(n.name): n.seen.toUtc().toIso8601String(),
    },
  };

  static HostileReport? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final hostiles = json['hostiles'];
    final around = json['around'];
    final nearby = json['nearby'];
    final friends = json['friends'];
    return HostileReport(
      hostiles: [
        if (hostiles is List)
          for (final h in hostiles) ?HostileCommander.tryFromJson(h),
      ],
      nearby: [
        if (around is List)
          for (final n in around) ?NearbyCommander.tryFromJson(n)
        // An older server tells only the keys.
        else if (nearby is Map)
          for (final e in nearby.entries)
            ?NearbyCommander.tryFromJson({'name': e.key, 'seen': e.value}),
      ],
      friends: [
        if (friends is List)
          for (final f in friends) ?Friend.tryFromJson(f),
      ],
    );
  }
}
