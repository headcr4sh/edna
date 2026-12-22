import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/inara/inara_commander.dart' show InaraCommander;
import 'package:edna/network/protocol.dart' show DataKind;

/// What EDSM publishes about a commander with a public profile: the ranks.
final class CommanderInfo {
  const CommanderInfo({this.ranks = const {}, this.progress = const {}});

  /// Rank titles per discipline, e.g. `Explore`: `Elite`.
  final Map<String, String> ranks;

  /// Progress in percent towards the next rank, per discipline.
  final Map<String, int> progress;

  /// Whether EDSM knows nothing (or the profile is private).
  bool get isEmpty => ranks.isEmpty;

  /// From the answer of `api-commander-v1/get-ranks`; empty for anything else
  /// (unknown commander, private profile, errors).
  static CommanderInfo fromEdsm(final Object? json) {
    if (json is! Map) return const CommanderInfo();
    final verbose = json['ranksVerbose'];
    final progress = json['progress'];
    return CommanderInfo(
      ranks: {
        if (verbose is Map)
          for (final e in verbose.entries)
            if (e.value is String) '${e.key}': e.value as String,
      },
      progress: {
        if (progress is Map)
          for (final e in progress.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
      },
    );
  }
}

/// Where a commander was last seen, as they share it at EDSM.
final class CommanderPosition {
  const CommanderPosition({
    required this.system,
    this.station,
    this.at,
    this.x,
    this.y,
    this.z,
    this.shipType,
    this.profileUrl,
  });

  final String system;

  /// The station they were docked at, if they were.
  final String? station;

  /// When they were there.
  final DateTime? at;

  /// The coordinates of [system], in light years.
  final double? x, y, z;

  final String? shipType;

  /// The page of the commander at EDSM.
  final String? profileUrl;

  /// From the answer of `api-logs-v1/get-position`; `null` when EDSM does
  /// not know the commander or they do not share where they are.
  static CommanderPosition? fromEdsm(final Object? json) {
    if (json is! Map || json['system'] is! String) return null;
    final coords = json['coordinates'];
    double? coord(final String key) => coords is Map && coords[key] is num
        ? (coords[key] as num).toDouble()
        : null;
    final date = json['date'];
    String? string(final String key) =>
        json[key] is String && (json[key] as String).isNotEmpty
        ? json[key] as String
        : null;
    return CommanderPosition(
      system: json['system'] as String,
      station: json['isDocked'] == true ? string('station') : null,
      // EDSM writes UTC as `2026-12-08 12:00:00`.
      at: date is String
          ? DateTime.tryParse('${date.replaceFirst(' ', 'T')}Z')
          : null,
      x: coord('x'),
      y: coord('y'),
      z: coord('z'),
      shipType: string('shipType'),
      profileUrl: string('url'),
    );
  }
}

/// Looks commanders up at EDSM and Inara: servers ask them, clients their
/// server, and both keep the answers in SQLite, see `RemoteData`.
class CommanderDirectory {
  CommanderDirectory({final RemoteData? data})
    : _data = data ?? RemoteData.instance;

  final RemoteData _data;

  /// What is known of [name]; empty if EDSM knows nothing or cannot be
  /// reached. With [keptFirst], an outdated answer is given at once, see
  /// [RemoteData.getKeptFirst].
  Future<CommanderInfo> lookup(
    final String name, {
    final bool keptFirst = false,
  }) async {
    final get = keptFirst ? _data.getKeptFirst : _data.get;
    try {
      return CommanderInfo.fromEdsm(
        await get(DataKind.edsmCommander, {'name': name}),
      );
    } on Object {
      return const CommanderInfo();
    }
  }

  /// Where [name] was last seen; `null` if EDSM does not tell or cannot be
  /// reached. [keptFirst] as for [lookup].
  Future<CommanderPosition?> position(
    final String name, {
    final bool keptFirst = false,
  }) async {
    final get = keptFirst ? _data.getKeptFirst : _data.get;
    try {
      return CommanderPosition.fromEdsm(
        await get(DataKind.edsmCommanderPosition, {'name': name}),
      );
    } on Object {
      return null;
    }
  }

  /// What Inara shows of [name], asked once while this directory lives: what
  /// is kept at once, renewed for the next time when it is outdated;
  /// `null` if Inara knows none or cannot be asked.
  Future<InaraCommander?> inara(final String name) =>
      _inara[commanderKey(name)] ??= _inaraOf(name);

  final Map<String, Future<InaraCommander?>> _inara = {};

  Future<InaraCommander?> _inaraOf(final String name) async {
    try {
      return InaraCommander.fromJson(
        await _data.getKeptFirst(DataKind.inaraCommander, {'name': name}),
      );
    } on Object {
      // Asked again when wanted next: Inara may only have been busy, see
      // `fetchInaraCommander`.
      _inara.remove(commanderKey(name));
      return null;
    }
  }
}
