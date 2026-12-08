import 'package:edna/player_journal/player_journal.dart';

/// A material was picked up or mined.
class PlayerJournalMaterialCollectedEventRecord
    extends PlayerJournalEventRecord {
  static const type = 'MaterialCollected';

  /// `Raw`, `Manufactured` or `Encoded`.
  final String? _category;
  String? get category => _category;

  final String? _name;
  String? get name => _name;

  final String? _nameLocalised;

  /// [name] as the player sees it, falling back to the raw value.
  String? get nameLocalised => _nameLocalised ?? _name;

  final int? _count;
  int? get count => _count;

  PlayerJournalMaterialCollectedEventRecord({
    required super.timestamp,
    final String? category,
    final String? name,
    final String? nameLocalised,
    final int? count,
  }) : _category = category,
       _name = name,
       _nameLocalised = nameLocalised,
       _count = count,
       super(event: PlayerJournalMaterialCollectedEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMaterialCollectedEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMaterialCollectedEventRecord(
      timestamp: timestamp,
      category: f.string('Category'),
      name: f.string('Name'),
      nameLocalised: f.string('Name_Localised'),
      count: f.integer('Count'),
    );
  }
}
