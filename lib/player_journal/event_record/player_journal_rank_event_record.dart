import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalRankEventRecord extends PlayerJournalEventRecord {
  static const type = 'Rank';

  final int _combat;
  int get combat => _combat;

  final int _trade;
  int get trade => _trade;

  final int _explore;
  int get explore => _explore;

  final int _empire;
  int get empire => _empire;

  final int _federation;
  int get federation => _federation;

  final int _cqc;
  int get cqc => _cqc;

  /// The Mercenary rank, only written since Odyssey (update 4.0).
  final int? _soldier;
  int? get soldier => _soldier;

  /// The Exobiologist rank, only written since Odyssey (update 4.0).
  final int? _exobiologist;
  int? get exobiologist => _exobiologist;

  PlayerJournalRankEventRecord({
    required super.timestamp,
    required final int combat,
    required final int trade,
    required final int explore,
    required final int empire,
    required final int federation,
    required final int cqc,
    final int? soldier,
    final int? exobiologist,
  }) : _combat = combat,
       _trade = trade,
       _explore = explore,
       _empire = empire,
       _federation = federation,
       _cqc = cqc,
       _soldier = soldier,
       _exobiologist = exobiologist,
       super(event: PlayerJournalRankEventRecord.type);
}
