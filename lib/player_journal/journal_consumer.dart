import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show PlayerJournalEventRecordSource;

/// What follows the journal and can go on after a restart from where it was,
/// without reading the session of the game again, see `SessionCheckpoints`.
abstract interface class JournalConsumer {
  /// Under which its state is saved.
  String get checkpointName;

  /// Begins anew with the events of [source].
  void listenTo(PlayerJournalEventRecordSource source);

  /// All the events so far made of it, as JSON; what is kept elsewhere is left
  /// out.
  Object? toCheckpoint();

  /// Goes on from what [toCheckpoint] told, right after [listenTo]. Throws if
  /// it cannot: then the session is read from its start.
  void resume(Object? json);
}

/// A [JournalConsumer] whose events wait in a place of their own, rather than
/// in [toCheckpoint], until another service took them.
abstract interface class JournalQueue implements JournalConsumer {
  /// Saves what waits now. Until that is done the journal must not count as
  /// read: what is not saved has to be read again. Throws if it cannot be.
  Future<void> saveQueue();
}
