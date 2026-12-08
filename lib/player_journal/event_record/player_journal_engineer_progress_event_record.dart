import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalEngineerProgressEventRecord
    extends PlayerJournalEventRecord {
  static const type = 'EngineerProgress';

  final String? _engineer;
  String? get engineer => _engineer;

  final String? _progress;
  String? get progress => _progress;

  final int? _engineerid;
  int? get engineerid => _engineerid;

  final int? _rank;
  int? get rank => _rank;

  final List<dynamic>? _engineers;
  List<dynamic>? get engineers => _engineers;

  PlayerJournalEngineerProgressEventRecord({
    required super.timestamp,
    this._engineer,
    this._progress,
    this._engineerid,
    this._rank,
    this._engineers,
  }) : super(event: PlayerJournalEngineerProgressEventRecord.type);
}
