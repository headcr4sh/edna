import 'package:edna/player_journal/event_record/player_journal_event_record.dart'
    show JournalPosition, PlayerJournalEventRecord;

/// What the session has read of the journal up to [position]: the importer
/// saves just as much, see `VisitedSystems.importJournals`.
final class JournalState {
  const JournalState({
    this.position,
    this.records = const [],
    this.recordsFrom,
    this.onRead,
    this.fid,
    this.since,
  });

  /// `null` if the journal does not come from files.
  final JournalPosition? position;

  /// The events of the file of [position] between [recordsFrom] and there: the
  /// importer takes them instead of reading the file again.
  final List<PlayerJournalEventRecord> records;

  /// `null` if there are no [records] to go by.
  final int? recordsFrom;

  /// Told how far the journal is saved.
  final void Function(JournalPosition position)? onRead;

  /// The commander who is in the game.
  final String? fid;

  /// When another one than before came into the game as [fid], or a new career
  /// began.
  final DateTime? since;
}
