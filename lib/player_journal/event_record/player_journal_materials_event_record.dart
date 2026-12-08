import 'package:edna/player_journal/player_journal.dart';

/// All materials the commander has, written at startup.
class PlayerJournalMaterialsEventRecord extends PlayerJournalEventRecord {
  static const type = 'Materials';

  final List<MaterialAmount> _raw;
  List<MaterialAmount> get raw => _raw;

  final List<MaterialAmount> _manufactured;
  List<MaterialAmount> get manufactured => _manufactured;

  final List<MaterialAmount> _encoded;
  List<MaterialAmount> get encoded => _encoded;

  PlayerJournalMaterialsEventRecord({
    required super.timestamp,
    final List<MaterialAmount> raw = const [],
    final List<MaterialAmount> manufactured = const [],
    final List<MaterialAmount> encoded = const [],
  }) : _raw = raw,
       _manufactured = manufactured,
       _encoded = encoded,
       super(event: PlayerJournalMaterialsEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMaterialsEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMaterialsEventRecord(
      timestamp: timestamp,
      raw: MaterialAmount.listOf(f.objects('Raw')),
      manufactured: MaterialAmount.listOf(f.objects('Manufactured')),
      encoded: MaterialAmount.listOf(f.objects('Encoded')),
    );
  }
}
