import 'package:edna/player_journal/player_journal.dart';

/// A commodity was sold at a market.
class PlayerJournalMarketSellEventRecord extends PlayerJournalEventRecord {
  static const type = 'MarketSell';

  final int? _marketId;
  int? get marketId => _marketId;

  /// The internal name of the commodity.
  final String? _commodity;
  String? get commodity => _commodity;

  final String? _commodityLocalised;

  /// [commodity] as the player sees it, falling back to the raw value.
  String? get commodityLocalised => _commodityLocalised ?? _commodity;

  final int? _count;
  int? get count => _count;

  final int? _sellPrice;
  int? get sellPrice => _sellPrice;

  final int? _totalSale;
  int? get totalSale => _totalSale;

  final int? _avgPricePaid;
  int? get avgPricePaid => _avgPricePaid;

  final bool? _illegalGoods;
  bool? get illegalGoods => _illegalGoods;

  final bool? _stolenGoods;
  bool? get stolenGoods => _stolenGoods;

  final bool? _blackMarket;
  bool? get blackMarket => _blackMarket;

  PlayerJournalMarketSellEventRecord({
    required super.timestamp,
    this._marketId,
    this._commodity,
    this._commodityLocalised,
    this._count,
    this._sellPrice,
    this._totalSale,
    this._avgPricePaid,
    this._illegalGoods,
    this._stolenGoods,
    this._blackMarket,
  }) : super(event: PlayerJournalMarketSellEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMarketSellEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMarketSellEventRecord(
      timestamp: timestamp,
      marketId: f.integer('MarketID'),
      commodity: f.string('Type'),
      commodityLocalised: f.string('Type_Localised'),
      count: f.integer('Count'),
      sellPrice: f.integer('SellPrice'),
      totalSale: f.integer('TotalSale'),
      avgPricePaid: f.integer('AvgPricePaid'),
      illegalGoods: f.boolean('IllegalGoods'),
      stolenGoods: f.boolean('StolenGoods'),
      blackMarket: f.boolean('BlackMarket'),
    );
  }
}
