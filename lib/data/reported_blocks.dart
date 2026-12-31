import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/player_journal/event_record/player_journal_event_record.dart'
    show JournalPosition, PlayerJournalEventRecord;

typedef _Entry = ({StateBlock<Object?> block, Set<String> events, bool gated});

/// A block to save: its JSON as text, the revision that is, and since which
/// [ReportedBlocks.reset] it was reported.
typedef BlockChange = ({String name, String text, int revision, int epoch});

/// A block as it was saved: its JSON, when the game reported it, and how
/// often it changed.
typedef SavedBlock = ({Object? json, DateTime at, int revision});

/// What the session knows from the journal up to [position], and has not saved
/// yet: the importer reads just as far, and saves both in one transaction, see
/// `VisitedSystems.importJournals`.
final class JournalState {
  const JournalState({
    this.position,
    this.records = const [],
    this.recordsFrom,
    this.onRead,
    this.fid,
    this.at,
    this.changes = const [],
    this.onSaved,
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

  /// The commander whose state it is.
  final String? fid;

  /// When the last event was written.
  final DateTime? at;
  final List<BlockChange> changes;
  final void Function(BlockChange change)? onSaved;

  bool get isSaved => fid == null || at == null || changes.isEmpty;
}

/// Tells which blocks of the state of the game have something to save.
///
/// At the start every block is empty, and stays so if the journal read does
/// not mention it. That is not the same as an empty hold, and must not
/// replace what was saved before: only what was reported since [reset] is.
class ReportedBlocks {
  final Map<String, _Entry> _blocks = {};
  final Map<String, int> _saved = {};
  final Set<String> _restated = {};
  final Set<String> _seen = {};
  int _epoch = 0;

  Iterable<String> get names => _blocks.keys;

  /// Watches [block]. The journal [events] say all there is about it: after
  /// one, it is saved even if it did not change - the hold was empty and still
  /// is. If [gated], it is not saved before: what is known till then is only
  /// what was added since.
  void watch<T>(
    final String name,
    final StateBlock<T> block, {
    final Set<String> events = const {},
    final bool? gated,
  }) {
    _blocks[name] = (
      block: block,
      events: events,
      gated: gated ?? events.isNotEmpty,
    );
    _saved[name] = block.revision;
  }

  /// Nothing was reported yet: another journal, or another commander.
  void reset() {
    _epoch++;
    _restated.clear();
    _seen.clear();
    ignoreCurrent();
  }

  /// Whatever the blocks say now did not come from the journal: a state which
  /// was read back, or is gone again. It is nothing to save.
  void ignoreCurrent() {
    for (final MapEntry(:key, :value) in _blocks.entries) {
      _saved[key] = value.block.revision;
    }
  }

  /// The journal reported [event].
  void onEvent(final String event) {
    for (final MapEntry(:key, :value) in _blocks.entries) {
      if (value.events.contains(event)) {
        _seen.add(key);
        _restated.add(key);
      }
    }
  }

  /// What is to be saved. It is told again until [saved].
  List<BlockChange> get changes => [
    for (final MapEntry(key: name, value: (:block, events: _, :gated))
        in _blocks.entries)
      if ((!gated || _seen.contains(name)) &&
          (_restated.contains(name) || block.revision != _saved[name]))
        (name: name, text: block.text, revision: block.revision, epoch: _epoch),
  ];

  /// [change] is saved.
  void saved(final BlockChange change) {
    if (change.epoch != _epoch) return;
    _saved[change.name] = change.revision;
    _restated.remove(change.name);
  }
}
