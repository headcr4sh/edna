import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalBackpackMaterialsEventRecord
    extends PlayerJournalEventRecord {
  static const type = 'BackpackMaterials';

  final List<dynamic>? _items;
  List<dynamic>? get items => _items;

  final List<dynamic>? _components;
  List<dynamic>? get components => _components;

  final List<dynamic>? _consumables;
  List<dynamic>? get consumables => _consumables;

  final List<dynamic>? _data;
  List<dynamic>? get data => _data;

  PlayerJournalBackpackMaterialsEventRecord({
    required super.timestamp,
    this._items,
    this._components,
    this._consumables,
    this._data,
  }) : super(event: PlayerJournalBackpackMaterialsEventRecord.type);
}
