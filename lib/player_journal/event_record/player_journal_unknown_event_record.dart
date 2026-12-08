import 'package:edna/player_journal/player_journal.dart';

/// An event E.D.N.A. does not know: its name is not in the
/// `journalEventCatalogue`, usually because a game update added it.
///
/// It is kept like any other record (with [rawJson]), so nothing is lost and
/// later code can still read it; [isKnown] is `false`. Each such name is
/// logged once, see [PlayerJournalEventRecord.fromJson], so that missing
/// events show up without flooding the log.
class PlayerJournalUnknownEventRecord extends PlayerJournalEventRecord {
  PlayerJournalUnknownEventRecord({
    required super.timestamp,
    required super.event,
  });
}
