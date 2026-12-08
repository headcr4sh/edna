import 'package:edna/data/remote_data.dart' show RemoteData;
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

  /// The disciplines in the order they are shown.
  static const disciplines = [
    'Combat',
    'Trade',
    'Explore',
    'Exobiologist',
    'Soldier',
    'CQC',
    'Federation',
    'Empire',
  ];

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

/// Looks commanders up at EDSM: servers ask EDSM, clients their server, and
/// both keep the answers in SQLite for an hour, see `RemoteData`.
class CommanderDirectory {
  CommanderDirectory({final RemoteData? data})
    : _data = data ?? RemoteData.instance;

  final RemoteData _data;

  /// What is known of [name]; empty if EDSM knows nothing or cannot be
  /// reached.
  Future<CommanderInfo> lookup(final String name) async {
    try {
      return CommanderInfo.fromEdsm(
        await _data.get(DataKind.edsmCommander, {'name': name}),
      );
    } on Object {
      return const CommanderInfo();
    }
  }
}
