import 'package:edna/fleet/fleet_tracker.dart';
import 'package:edna/frontier/capi_model.dart' show shipTypeName;

/// One last confirmed fleet location. Coordinates always come from galaxy.db.
final class FleetLocation {
  const FleetLocation({
    required this.system,
    required this.label,
    this.address,
    this.station,
    this.carrier = false,
  });

  final String system;
  final String? address;
  final String label;
  final String? station;
  final bool carrier;

  Map<String, Object?> toJson() => {
    'system': system,
    'label': label,
    'address': ?address,
    'station': ?station,
    if (carrier) 'carrier': true,
  };

  static List<FleetLocation> listFromJson(final Object? json) => [
    if (json is List)
      for (final item in json)
        if (item case {
          'system': final String system,
          'label': final String label,
        })
          FleetLocation(
            system: system,
            label: label,
            address: _text(item['address']),
            station: _text(item['station']),
            carrier: item['carrier'] == true,
          ),
  ];
}

String? _text(final Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// The part of one commander's journal needed between shipyard visits.
/// StoredShips is a snapshot, not a login event. Its ShipMarketID lets us
/// follow ships aboard the carrier even when the commander is elsewhere.
final class FleetManifest {
  FleetManifest([final Map<String, dynamic> data = const {}])
    : _ships = {
        for (final ship
            in FleetState.tryFromJson(data)?.ships ?? const <StoredShip>[])
          ship.id: ship,
      },
      _activeId = data['activeId'] as int?,
      _activeName = _text(data['activeName']),
      _yard = data['yard'] as Map<String, dynamic>?,
      _carrierId = data['carrierId'] as int?,
      _carrierName = _text(data['carrierName']),
      _callsign = _text(data['callsign']),
      _system = _text(data['system']),
      _address = _text(data['address']);

  final Map<int, StoredShip> _ships;
  int? _activeId;
  String? _activeName;
  Map<String, dynamic>? _yard;
  int? _carrierId;
  String? _carrierName, _callsign, _system, _address;

  Map<String, Object?> toJson() => {
    'ships': [for (final ship in _ships.values) ship.toJson()],
    'activeId': ?_activeId,
    'activeName': ?_activeName,
    'yard': ?_yard,
    'carrierId': ?_carrierId,
    'carrierName': ?_carrierName,
    'callsign': ?_callsign,
    'system': ?_system,
    'address': ?_address,
  };

  static const events = {
    'LoadGame',
    'Loadout',
    'SetUserShipName',
    'StoredShips',
    'ShipyardSwap',
    'ShipyardBuy',
    'ShipyardSell',
    'ShipyardTransfer',
    'SellShipOnRebuy',
    'CarrierStats',
    'CarrierLocation',
    'CarrierBuy',
    'CarrierNameChange',
    'CarrierJump',
    'Docked',
    'Location',
  };

  static final journalLine = RegExp(
    r'"event"\s*:\s*"(' + events.join('|') + r')"',
  );

  void apply(final Map<String, dynamic> event) {
    final market = event['MarketID'];
    final system = _text(
      event['event'] == 'CarrierBuy' ? event['Location'] : event['StarSystem'],
    );
    final address = event['SystemAddress'];
    final shipId = event['ShipID'];
    switch (event['event']) {
      case 'LoadGame' || 'Loadout' || 'SetUserShipName':
        if (shipId is! int) return;
        _activeId = shipId;
        _activeName = _text(event['ShipName']) ?? _text(event['UserShipName']);
        _ships.remove(shipId);
      case 'CarrierStats' ||
          'CarrierLocation' ||
          'CarrierBuy' ||
          'CarrierNameChange':
        // Older journals have no CarrierType. Modern ones also report
        // squadron carriers that must never replace a personal carrier.
        // CarrierNameChange sometimes writes the type under an empty key.
        final type = event['CarrierType'] ?? event[''];
        final id = event['CarrierID'];
        if ((type != null && type != 'FleetCarrier') || id is! int) return;
        if (_carrierId != id) {
          _carrierId = id;
          _carrierName = _callsign = _system = _address = null;
        }
        _carrierName = _text(event['Name']) ?? _carrierName;
        _callsign = _text(event['Callsign']) ?? _callsign;
        if (system != null) {
          _system = system;
          _address = address is int ? address.toString() : null;
        }
      case 'CarrierJump' || 'Docked' || 'Location' || 'StoredShips':
        if (market is int && system != null) {
          final same =
              _yard?['MarketID'] == market && _yard?['StarSystem'] == system;
          final known = same ? (_yard?['SystemAddress']) : null;
          _yard = {
            'MarketID': market,
            'StarSystem': system,
            'SystemAddress': ?(address is int ? address : known),
            'StationName': ?_text(event['StationName']),
          };
          // Docking or riding a carrier does not establish ownership.
          if (_carrierId == market) {
            _callsign ??= _text(event['StationName']);
            _address =
                _yard?['SystemAddress']?.toString() ??
                (system == _system ? _address : null);
            _system = system;
          }
        }
        if (event['event'] == 'StoredShips') {
          final tracker = FleetTracker()
            ..apply({
              if (_yard?['MarketID'] == market &&
                  _yard?['StarSystem'] == system)
                ...?_yard,
              ...event,
            });
          _ships.clear();
          for (final ship in tracker.state.ships) {
            if (!ship.inTransit) _ships[ship.id] = ship;
          }
        }
      case 'ShipyardSwap' || 'ShipyardBuy':
        final old = event['StoreShipID'];
        final type = _text(event['StoreOldShip']);
        final here = _yard;
        if (old is int &&
            type != null &&
            market is int &&
            here?['MarketID'] == market) {
          _ships[old] = StoredShip(
            id: old,
            type: type,
            name: old == _activeId ? _activeName : null,
            marketId: market,
            system: _text(here?['StarSystem']),
            address: here?['SystemAddress']?.toString(),
            station: _text(here?['StationName']),
          );
        }
        _ships.remove(event['SellShipID']);
        _ships.remove(shipId);
      case 'ShipyardSell' || 'SellShipOnRebuy' || 'ShipyardTransfer':
        _ships.remove(event['SellShipID'] ?? event['SellShipId'] ?? shipId);
    }
  }

  /// Resolve name-only reports only when the name is unambiguous in the
  /// local catalogue. An unknown address stays absent until more is known.
  List<FleetLocation> locations([
    final Map<String, String> addresses = const {},
  ]) {
    final result = <FleetLocation>[];
    if (_system case final system?) {
      final label = [_carrierName, _callsign].whereType<String>().join(' · ');
      result.add(
        FleetLocation(
          system: system,
          address: _address ?? addresses[system],
          label: label.isEmpty ? '#$_carrierId' : label,
          carrier: true,
        ),
      );
    }
    for (final ship in _ships.values) {
      final aboard =
          _carrierId != null && ship.marketId == _carrierId && _system != null;
      final system = aboard ? _system : ship.system;
      if (system == null) continue;
      result.add(
        FleetLocation(
          system: system,
          address: (aboard ? _address : ship.address) ?? addresses[system],
          station: aboard ? _callsign ?? ship.station : ship.station,
          label: [?ship.name, shipTypeName(ship.type)].join(' · '),
        ),
      );
    }
    return result;
  }
}
