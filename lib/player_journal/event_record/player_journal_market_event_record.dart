import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalMarketEventRecord extends PlayerJournalEventRecord {
  static const type = 'Market';

  final int? _marketid;
  int? get marketid => _marketid;

  final String? _stationname;
  String? get stationname => _stationname;

  final String? _stationtype;
  String? get stationtype => _stationtype;

  final String? _starsystem;
  String? get starsystem => _starsystem;

  PlayerJournalMarketEventRecord({
    required super.timestamp,
    this._marketid,
    this._stationname,
    this._stationtype,
    this._starsystem,
  }) : super(event: PlayerJournalMarketEventRecord.type);
}
