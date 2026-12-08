import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalStatisticsEventRecord extends PlayerJournalEventRecord {
  static const type = 'Statistics';

  final Map<String, dynamic>? _bankAccount;
  Map<String, dynamic>? get bankAccount => _bankAccount;

  final Map<String, dynamic>? _combat;
  Map<String, dynamic>? get combat => _combat;

  final Map<String, dynamic>? _crime;
  Map<String, dynamic>? get crime => _crime;

  final Map<String, dynamic>? _smuggling;
  Map<String, dynamic>? get smuggling => _smuggling;

  final Map<String, dynamic>? _trading;
  Map<String, dynamic>? get trading => _trading;

  final Map<String, dynamic>? _mining;
  Map<String, dynamic>? get mining => _mining;

  final Map<String, dynamic>? _exploration;
  Map<String, dynamic>? get exploration => _exploration;

  final Map<String, dynamic>? _passengers;
  Map<String, dynamic>? get passengers => _passengers;

  /// The passenger missions per kind of passenger (journal version 38),
  /// from `Passengers_Missions_<Kind>_<vip|bulk>_<delivered|ejected>`; the
  /// kinds are e.g. `Tourist` and `Refugee`, the `Passengers_Missions_Bulk`
  /// totals do not belong to a kind.
  Map<String, PassengerStats> get passengersByKind {
    final result = <String, PassengerStats>{};
    final pattern = RegExp(
      r'^Passengers_Missions_(.+)_(vip|bulk)_(delivered|ejected)$',
      caseSensitive: false,
    );
    for (final entry in (_passengers ?? const <String, dynamic>{}).entries) {
      final match = pattern.firstMatch(entry.key);
      final count = entry.value;
      if (match == null || count is! num) continue;
      final kind = match.group(1)!.replaceAll(' ', '');
      final stats = result[kind] ?? const PassengerStats();
      final vip = match.group(2)!.toLowerCase() == 'vip';
      final delivered = match.group(3)!.toLowerCase() == 'delivered';
      result[kind] = stats.plus(
        vip: vip,
        delivered: delivered,
        count: count.toInt(),
      );
    }
    return result;
  }

  final Map<String, dynamic>? _searchAndRescue;
  Map<String, dynamic>? get searchAndRescue => _searchAndRescue;

  final Map<String, dynamic>? _tgEncounters;
  Map<String, dynamic>? get tgEncounters => _tgEncounters;

  final Map<String, dynamic>? _crafting;
  Map<String, dynamic>? get crafting => _crafting;

  final Map<String, dynamic>? _crew;
  Map<String, dynamic>? get crew => _crew;

  final Map<String, dynamic>? _multicrew;
  Map<String, dynamic>? get multicrew => _multicrew;

  final Map<String, dynamic>? _materialTraderStats;
  Map<String, dynamic>? get materialTraderStats => _materialTraderStats;

  final Map<String, dynamic>? _cqc;
  Map<String, dynamic>? get cqc => _cqc;

  final Map<String, dynamic>? _fleetcarrier;
  Map<String, dynamic>? get fleetcarrier => _fleetcarrier;

  PlayerJournalStatisticsEventRecord({
    required super.timestamp,
    final Map<String, dynamic>? bankAccount,
    final Map<String, dynamic>? combat,
    final Map<String, dynamic>? crime,
    final Map<String, dynamic>? smuggling,
    final Map<String, dynamic>? trading,
    final Map<String, dynamic>? mining,
    final Map<String, dynamic>? exploration,
    final Map<String, dynamic>? passengers,
    final Map<String, dynamic>? searchAndRescue,
    final Map<String, dynamic>? tgEncounters,
    final Map<String, dynamic>? crafting,
    final Map<String, dynamic>? crew,
    final Map<String, dynamic>? multicrew,
    final Map<String, dynamic>? materialTraderStats,
    final Map<String, dynamic>? cqc,
    final Map<String, dynamic>? fleetcarrier,
  }) : _bankAccount = bankAccount,
       _combat = combat,
       _crime = crime,
       _smuggling = smuggling,
       _trading = trading,
       _mining = mining,
       _exploration = exploration,
       _passengers = passengers,
       _searchAndRescue = searchAndRescue,
       _tgEncounters = tgEncounters,
       _crafting = crafting,
       _crew = crew,
       _multicrew = multicrew,
       _materialTraderStats = materialTraderStats,
       _cqc = cqc,
       _fleetcarrier = fleetcarrier,
       super(event: PlayerJournalStatisticsEventRecord.type);
}

/// How many passengers of one kind were delivered and lost.
final class PassengerStats {
  const PassengerStats({
    this.vipDelivered = 0,
    this.vipEjected = 0,
    this.bulkDelivered = 0,
    this.bulkEjected = 0,
  });

  final int vipDelivered;
  final int vipEjected;
  final int bulkDelivered;
  final int bulkEjected;

  int get delivered => vipDelivered + bulkDelivered;
  int get ejected => vipEjected + bulkEjected;

  PassengerStats plus({
    required final bool vip,
    required final bool delivered,
    required final int count,
  }) => PassengerStats(
    vipDelivered: vipDelivered + (vip && delivered ? count : 0),
    vipEjected: vipEjected + (vip && !delivered ? count : 0),
    bulkDelivered: bulkDelivered + (!vip && delivered ? count : 0),
    bulkEjected: bulkEjected + (!vip && !delivered ? count : 0),
  );
}
