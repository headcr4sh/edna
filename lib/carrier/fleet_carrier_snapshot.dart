import 'package:edna/carrier/carrier_orders.dart';
import 'package:edna/carrier/carrier_tracker.dart';

/// The carrier of the active commander as seen by both desktop and web.
final class FleetCarrierSnapshot {
  const FleetCarrierSnapshot({
    required this.carrier,
    this.cargo = const {},
    this.cargoTotal,
    this.modulePackSpace,
    this.shipPackSpace,
    this.cargoHasBaseline = false,
    this.dynamicAt,
    this.frontierAt,
    this.historyRevision = 0,
    this.details = const {},
    this.orders = const {},
  });

  final CarrierState carrier;
  final Map<String, int> cargo;

  /// The independent total from the last reading, adjusted for known moves.
  final int? cargoTotal;
  final int? modulePackSpace;
  final int? shipPackSpace;
  final bool cargoHasBaseline;
  final DateTime? dynamicAt;
  final DateTime? frontierAt;
  final int historyRevision;
  final Map<String, Object?> details;
  final Map<CarrierMarket, List<CarrierOrder>> orders;

  int get listedCargo => cargo.values.fold(0, (total, tons) => total + tons);

  bool get cargoDisagrees =>
      cargo.values.any((tons) => tons < 0) ||
      (cargoTotal != null && cargoTotal != listedCargo);

  Map<String, Object?> toJson() => {
    ...carrier.toJson(),
    'storedCarrier': true,
    if (cargo.isNotEmpty) 'inventory': cargo,
    'cargoTotal': ?cargoTotal,
    'modulePackSpace': ?modulePackSpace,
    'shipPackSpace': ?shipPackSpace,
    if (cargoHasBaseline) 'cargoHasBaseline': true,
    'dynamicAt': ?dynamicAt?.toIso8601String(),
    'frontierAt': ?frontierAt?.toIso8601String(),
    if (historyRevision != 0) 'historyRevision': historyRevision,
    if (details.isNotEmpty) 'frontierDetails': details,
    if (orders.values.any((list) => list.isNotEmpty))
      'orders': {
        for (final entry in orders.entries)
          if (entry.value.isNotEmpty)
            entry.key.name: [for (final order in entry.value) order.toJson()],
      },
  };

  static FleetCarrierSnapshot? tryFromJson(final Object? value) {
    if (value is! Map || value['storedCarrier'] != true) return null;
    final carrier = CarrierState.tryFromJson(value);
    if (carrier == null) return null;
    final details = value['frontierDetails'];
    return FleetCarrierSnapshot(
      carrier: carrier,
      cargo: Map.unmodifiable({
        if (value['inventory'] case final Map<Object?, Object?> cargo)
          for (final entry in cargo.entries)
            if (entry.key is String && entry.value is int)
              entry.key as String: entry.value as int,
      }),
      cargoTotal: value['cargoTotal'] as int?,
      modulePackSpace: value['modulePackSpace'] as int?,
      shipPackSpace: value['shipPackSpace'] as int?,
      cargoHasBaseline: value['cargoHasBaseline'] == true,
      dynamicAt: DateTime.tryParse('${value['dynamicAt']}'),
      frontierAt: DateTime.tryParse('${value['frontierAt']}'),
      historyRevision: value['historyRevision'] as int? ?? 0,
      details: details is Map ? Map<String, Object?>.from(details) : const {},
      orders: {
        if (value['orders'] case final Map<Object?, Object?> orders)
          for (final board in CarrierMarket.values)
            if (orders[board.name] case final List<Object?> rows)
              board: rows
                  .whereType<Map<Object?, Object?>>()
                  .map(CarrierOrder.fromJson)
                  .toList(),
      },
    );
  }
}
