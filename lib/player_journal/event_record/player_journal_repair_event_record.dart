import 'package:edna/player_journal/player_journal.dart';

/// A module, the hull or the canopy was repaired at a station.
///
/// Since update 4.0 the game lists the repaired items in [items]; before that it
/// wrote a single [item].
class PlayerJournalRepairEventRecord extends PlayerJournalEventRecord {
  static const type = 'Repair';

  final String? _item;
  String? get item => _item;

  final String? _itemLocalised;

  /// [item] as the player sees it, falling back to the raw value.
  String? get itemLocalised => _itemLocalised ?? _item;

  final List<dynamic>? _items;
  List<dynamic>? get items => _items;

  final int? _cost;
  int? get cost => _cost;

  PlayerJournalRepairEventRecord({
    required super.timestamp,
    final String? item,
    final String? itemLocalised,
    final List<dynamic>? items,
    final int? cost,
  }) : _item = item,
       _itemLocalised = itemLocalised,
       _items = items,
       _cost = cost,
       super(event: PlayerJournalRepairEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalRepairEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalRepairEventRecord(
      timestamp: timestamp,
      item: f.string('Item'),
      itemLocalised: f.string('Item_Localised'),
      items: f.list('Items'),
      cost: f.integer('Cost'),
    );
  }
}
