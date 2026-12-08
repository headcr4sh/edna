import 'package:edna/player_journal/player_journal.dart';

/// An event of the catalogue which has no record class of its own.
///
/// Most journal events are only of interest to one feature, if any, and a
/// class per event would mostly repeat the journal documentation. This record
/// knows its [definition] and reads its fields through the safe typed getters
/// of [PlayerJournalEventRecord] (`string('StarSystem')`, `integer('Count')`,
/// `localised('Name')`, ...). An event which a feature needs to read often
/// should get a dedicated record instead.
class PlayerJournalGenericEventRecord extends PlayerJournalEventRecord {
  final JournalEventDefinition _definition;

  /// The catalogue entry of this event; never `null`, unlike
  /// [PlayerJournalEventRecord.definition] in general.
  @override
  JournalEventDefinition get definition => _definition;

  PlayerJournalGenericEventRecord({
    required super.timestamp,
    required final JournalEventDefinition definition,
  }) : _definition = definition,
       super(event: definition.name);
}
