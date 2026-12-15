import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalSynthesisEventRecord extends PlayerJournalEventRecord {
  static const type = 'Synthesis';

  final String? _name;
  String? get name => _name;

  /// How many of each material, by its name in the journal.
  final Map<String, int>? _materials;
  Map<String, int>? get materials => _materials;

  PlayerJournalSynthesisEventRecord({
    required super.timestamp,
    this._name,
    this._materials,
  }) : super(event: PlayerJournalSynthesisEventRecord.type);
}
