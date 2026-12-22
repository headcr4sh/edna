/// Something both the journal and the Frontier Companion API tell, each at a
/// time of its own. They may contradict each other.
///
/// ```dart
/// final name = Sourced(journal: 'Old', journalAt: t1, frontier: 'New', frontierAt: t2);
/// name.shown; // 'New' if t2 is later than t1
/// ```
final class Sourced<T extends Object> {
  const Sourced({this.journal, this.journalAt, this.frontier, this.frontierAt});

  final T? journal;
  final DateTime? journalAt;
  final T? frontier;

  /// When Frontier answered - for an answer from the cache that is when it
  /// was asked for, not when it was read.
  final DateTime? frontierAt;

  /// Frontier may still tell the state before an event if it is asked right
  /// after it, as E.D.N.A. does: only an answer later than this counts as
  /// newer than the journal.
  static const lag = Duration(minutes: 1);

  /// Whether an answer of [frontierAt] is newer than what the journal said at
  /// [journalAt]. Without both times it is not known to be.
  static bool isNewer(final DateTime? frontierAt, final DateTime? journalAt) =>
      frontierAt != null &&
      journalAt != null &&
      frontierAt.isAfter(journalAt.add(lag));

  bool get _frontierWins => isNewer(frontierAt, journalAt);

  /// The newer of the two, or the only one known.
  T? get shown => _frontierWins ? frontier ?? journal : journal ?? frontier;

  /// What the journal says, if it contradicts a newer answer of Frontier.
  /// An older answer which differs is merely outdated, not a contradiction.
  T? contradicted(final bool Function(T a, T b) same) {
    final (j, f) = (journal, frontier);
    return j != null && f != null && _frontierWins && !same(j, f) ? j : null;
  }

  Map<String, Object?> toJson(final Object? Function(T value) encode) => {
    if (journal case final value?) 'journal': encode(value),
    'journalAt': ?journalAt?.toUtc().toIso8601String(),
    if (frontier case final value?) 'frontier': encode(value),
    'frontierAt': ?frontierAt?.toUtc().toIso8601String(),
  };

  static Sourced<T> fromJson<T extends Object>(
    final Object? json,
    final T? Function(Object? json) decode,
  ) => json is Map
      ? Sourced(
          journal: decode(json['journal']),
          journalAt: DateTime.tryParse('${json['journalAt']}'),
          frontier: decode(json['frontier']),
          frontierAt: DateTime.tryParse('${json['frontierAt']}'),
        )
      : const Sourced();
}
