import 'package:edna/player_journal/journal_state.dart' show JournalState;
import 'package:edna/player_journal/player_journal.dart'
    show JournalPosition, PlayerJournalEventRecord;

/// The records the session read from the journal and `galaxy.db` does not have
/// yet, and how far the journal is read.
class JournalBacklog {
  /// Where the last event taken - or left out, see `commanderEvents` - ends.
  JournalPosition? get position => _position;
  JournalPosition? _position;

  /// The records of the file read last: all of them after [_from].
  final List<PlayerJournalEventRecord> _records = [];
  int _from = 0;

  void clear() {
    _position = null;
    _records.clear();
    _from = 0;
  }

  /// Goes on from [position]: what is before it is not known here.
  void resume(final JournalPosition position) {
    _position = position;
    _from = position.end;
  }

  void add(final PlayerJournalEventRecord record) {
    final position = record.position;
    if (position != null) {
      if (position.path != _position?.path) {
        _records.clear();
        _from = 0;
      }
      _records.add(record);
    }
    _position = position;
  }

  void _onSaved(final JournalPosition position) {
    if (position.path != _position?.path || position.end <= _from) return;
    _records.removeWhere((r) => r.position!.end <= position.end);
    _from = position.end;
  }

  /// What is to be saved now of the commander [fid], in the game [since].
  JournalState state(final String? fid, final DateTime? since) => JournalState(
    position: _position,
    records: List.of(_records),
    recordsFrom: _from,
    onRead: _onSaved,
    fid: fid,
    since: since,
  );
}
