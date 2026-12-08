import 'package:edna/player_journal/player_journal.dart';

/// The commander switched to another ship they own at this station.
class PlayerJournalShipyardSwapEventRecord extends PlayerJournalEventRecord {
  static const type = 'ShipyardSwap';

  final String? _shipType;
  String? get shipType => _shipType;

  final String? _shipTypeLocalised;

  /// [shipType] as the player sees it, falling back to the raw value.
  String? get shipTypeLocalised => _shipTypeLocalised ?? _shipType;

  final int? _shipId;
  int? get shipId => _shipId;

  final String? _storeOldShip;
  String? get storeOldShip => _storeOldShip;

  final int? _storeShipId;
  int? get storeShipId => _storeShipId;

  final String? _sellOldShip;
  String? get sellOldShip => _sellOldShip;

  final int? _sellShipId;
  int? get sellShipId => _sellShipId;

  final int? _marketId;
  int? get marketId => _marketId;

  PlayerJournalShipyardSwapEventRecord({
    required super.timestamp,
    final String? shipType,
    final String? shipTypeLocalised,
    final int? shipId,
    final String? storeOldShip,
    final int? storeShipId,
    final String? sellOldShip,
    final int? sellShipId,
    final int? marketId,
  }) : _shipType = shipType,
       _shipTypeLocalised = shipTypeLocalised,
       _shipId = shipId,
       _storeOldShip = storeOldShip,
       _storeShipId = storeShipId,
       _sellOldShip = sellOldShip,
       _sellShipId = sellShipId,
       _marketId = marketId,
       super(event: PlayerJournalShipyardSwapEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalShipyardSwapEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalShipyardSwapEventRecord(
      timestamp: timestamp,
      shipType: f.string('ShipType'),
      shipTypeLocalised: f.string('ShipType_Localised'),
      shipId: f.integer('ShipID'),
      storeOldShip: f.string('StoreOldShip'),
      storeShipId: f.integer('StoreShipID'),
      sellOldShip: f.string('SellOldShip'),
      sellShipId: f.integer('SellShipID'),
      marketId: f.integer('MarketID'),
    );
  }
}
