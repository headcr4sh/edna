import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalProgressEventRecord extends PlayerJournalEventRecord {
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

  static const type = 'Progress';
  PlayerJournalProgressEventRecord({
    required super.timestamp,
    required this._combat,
    required this._trade,
    required this._explore,
    required this._empire,
    required this._federation,
    required this._cqc,
    this._soldier,
    this._exobiologist,
  }) : super(event: PlayerJournalProgressEventRecord.type);
}
