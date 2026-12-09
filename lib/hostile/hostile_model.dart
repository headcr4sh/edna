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

/// The hostile commanders, and when each commander was last noticed in the
/// system the player is in now.
final class HostileReport {
  const HostileReport({this.hostiles = const [], this.nearby = const {}});

  /// Newest first.
  final List<HostileCommander> hostiles;

  /// When commanders were noticed in the current system, by [commanderKey]:
  /// targeted, writing in the local chat, interdicting or attacking.
  final Map<String, DateTime> nearby;

  /// How long a commander noticed counts as still being there.
  static const Duration inRangeFor = Duration(minutes: 10);

  bool get isEmpty => hostiles.isEmpty && nearby.isEmpty;

  HostileCommander? hostile(final String name) {
    final key = commanderKey(name);
    for (final h in hostiles) {
      if (commanderKey(h.name) == key) return h;
    }
    return null;
  }

  /// The hostile commanders noticed in the current system lately.
  List<HostileCommander> inRange(final DateTime now) => [
    for (final h in hostiles)
      if (nearby[commanderKey(h.name)] case final at?
          when now.difference(at) < inRangeFor)
        h,
  ];

  Map<String, Object?> toJson() => {
    'hostiles': [for (final h in hostiles) h.toJson()],
    'nearby': {
      for (final e in nearby.entries) e.key: e.value.toUtc().toIso8601String(),
    },
  };

  static HostileReport? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final hostiles = json['hostiles'];
    final nearby = json['nearby'];
    return HostileReport(
      hostiles: [
        if (hostiles is List)
          for (final h in hostiles) ?HostileCommander.tryFromJson(h),
      ],
      nearby: {
        if (nearby is Map)
          for (final e in nearby.entries)
            '${e.key}': ?DateTime.tryParse('${e.value}'),
      },
    );
  }
}
