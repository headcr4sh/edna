import 'package:edna/l10n/tr.dart';

/// How the format of a journal compares with what E.D.N.A. knows, judged by
/// the game version its `Fileheader` names: Frontier changes the format of
/// events with new versions of the game.
enum JournalFormat {
  /// A version E.D.N.A. is made for.
  supported,

  /// Older than [oldestSupportedGame]: the legacy game (Horizons 3.8) or
  /// before. Events and fields have changed since.
  outdated,

  /// Newer than [newestTestedGame]: E.D.N.A. may not know of new events and
  /// changed fields yet.
  newer,

  /// No version, or none E.D.N.A. can read.
  unknown;

  /// Whether lines E.D.N.A. cannot read are to be expected.
  bool get expectsProblems => this == outdated || this == newer;
}

/// The oldest game version whose journal E.D.N.A. is made for (major,
/// minor): the live game since Odyssey update 14.
const (int, int) oldestSupportedGame = (4, 0);

/// The newest game version whose journals E.D.N.A. was tested with.
const (int, int) newestTestedGame = (4, 4);

/// Major and minor of a `gameversion` like `4.4.2.1`, `3.8.0.404` or
/// `4.0.0.1904 (beta)`; `null` if it does not start with two numbers.
(int, int)? gameVersionNumbers(final String? gameVersion) {
  final match = RegExp(r'^\s*(\d+)\.(\d+)').firstMatch(gameVersion ?? '');
  if (match == null) return null;
  return (int.parse(match.group(1)!), int.parse(match.group(2)!));
}

int _compare((int, int) a, (int, int) b) =>
    a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2);

/// The format of a journal written by [gameVersion], see [JournalFormat].
JournalFormat journalFormatOf(final String? gameVersion) {
  final version = gameVersionNumbers(gameVersion);
  if (version == null) return JournalFormat.unknown;
  if (_compare(version, oldestSupportedGame) < 0) return JournalFormat.outdated;
  if (_compare(version, newestTestedGame) > 0) return JournalFormat.newer;
  return JournalFormat.supported;
}

/// What to tell the player about a journal of [gameVersion]; `null` if
/// there is nothing to tell.
String? journalFormatNotice(final String? gameVersion) =>
    switch (journalFormatOf(gameVersion)) {
      JournalFormat.outdated => tr(
        'The journal is from game version {version}, older than E.D.N.A. '
        'supports. It is read anyway; some events may be missing or shown '
        'wrongly.',
        {'version': gameVersion!.trim()},
      ),
      JournalFormat.newer => tr(
        'The journal is from game version {version}, newer than E.D.N.A. '
        'knows. It is read anyway; some events may be missing or shown '
        'wrongly until E.D.N.A. is updated.',
        {'version': gameVersion!.trim()},
      ),
      _ => null,
    };

/// The format of the journal being read now, for the warnings of the parser:
/// set from its `Fileheader`, see `SessionStorage`.
JournalFormat currentJournalFormat = JournalFormat.unknown;

/// The game version [currentJournalFormat] was judged by.
String? currentJournalGameVersion;
