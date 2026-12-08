import 'package:edna/player_journal/player_journal.dart';

/// A commodity was bought at a market.
class PlayerJournalMarketBuyEventRecord extends PlayerJournalEventRecord {
  static const type = 'MarketBuy';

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

  final int? _buyPrice;
  int? get buyPrice => _buyPrice;

  final int? _totalCost;
  int? get totalCost => _totalCost;

  PlayerJournalMarketBuyEventRecord({
    required super.timestamp,
    final int? marketId,
    final String? commodity,
    final String? commodityLocalised,
    final int? count,
    final int? buyPrice,
    final int? totalCost,
  }) : _marketId = marketId,
       _commodity = commodity,
       _commodityLocalised = commodityLocalised,
       _count = count,
       _buyPrice = buyPrice,
       _totalCost = totalCost,
       super(event: PlayerJournalMarketBuyEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMarketBuyEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMarketBuyEventRecord(
      timestamp: timestamp,
      marketId: f.integer('MarketID'),
      commodity: f.string('Type'),
      commodityLocalised: f.string('Type_Localised'),
      count: f.integer('Count'),
      buyPrice: f.integer('BuyPrice'),
      totalCost: f.integer('TotalCost'),
    );
  }
}
