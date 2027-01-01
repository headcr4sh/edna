import 'package:edna/fleet/fleet.dart';
import 'package:edna/fleet/sourced.dart';
import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/player_state/state_table.dart';

String? _text(final Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;
int? _int(final Object? value) => value is num ? value.toInt() : null;
List<Object?> _list(final Object? value) => value is List ? value : const [];
DateTime? _time(final Object? value) => DateTime.tryParse('$value');

final _noShip = RegExp(
  'suit|testbuggy|_srv|_fighter|_taxi|_dropship',
  caseSensitive: false,
);

/// Whether [type] is what `LoadGame` names as the ship on foot, in an SRV or
/// a taxi.
bool isNoShip(final String type) => _noShip.hasMatch(type);

/// A ship of the commander as the journal told of it last, at [at].
final class JournalShip {
  const JournalShip({
    required this.id,
    required this.type,
    this.at,
    this.name,
    this.ident,
    this.system,
    this.station,
    this.marketId,
    this.address,
    this.value,
    this.hot = false,
    this.transferPrice,
    this.transferSeconds,
    this.inTransit = false,
    this.arrives,
  });

  final int id;

  /// Empty where the journal did not name it.
  final String type;
  final DateTime? at;
  final String? name;
  final String? ident;
  final String? system;
  final String? station;
  final int? marketId;
  final String? address;
  final int? value;
  final bool hot;
  final int? transferPrice;
  final int? transferSeconds;

  /// On its way to an unknown place or for an unknown time, see [arrives].
  final bool inTransit;

  /// When it arrives (or did) at [system].
  final DateTime? arrives;

  JournalShip withoutTransfer() => tryFromJson(
    toJson()
      ..remove('transferPrice')
      ..remove('transferSeconds'),
  )!;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'at': ?at?.toUtc().toIso8601String(),
    'name': ?name,
    'ident': ?ident,
    'system': ?system,
    'station': ?station,
    'marketId': ?marketId,
    'address': ?address,
    'value': ?value,
    if (hot) 'hot': true,
    'transferPrice': ?transferPrice,
    'transferSeconds': ?transferSeconds,
    if (inTransit) 'inTransit': true,
    'arrives': ?arrives?.toUtc().toIso8601String(),
  };

  static JournalShip? tryFromJson(final Object? j) {
    if (j is! Map || j['id'] is! num || j['type'] is! String) return null;
    return JournalShip(
      id: _int(j['id'])!,
      type: j['type'] as String,
      at: _time(j['at']),
      name: _text(j['name']),
      ident: _text(j['ident']),
      system: _text(j['system']),
      station: _text(j['station']),
      marketId: _int(j['marketId']),
      address: _text(j['address']),
      value: _int(j['value']),
      hot: j['hot'] == true,
      transferPrice: _int(j['transferPrice']),
      transferSeconds: _int(j['transferSeconds']),
      inTransit: j['inTransit'] == true,
      arrives: _time(j['arrives']),
    );
  }
}

/// The part of one commander's journal needed between shipyard visits: their
/// ships, stored modules and the position of their carrier, kept in
/// `galaxy.db`, see [tables].
/// StoredShips is a snapshot, not a login event. Its ShipMarketID lets us
/// follow ships aboard the carrier even when the commander is elsewhere.
final class FleetManifest {
  /// Goes on from [data], as [toJson] tells it - or as older versions of
  /// E.D.N.A. saved it.
  FleetManifest([final Map<String, dynamic> data = const {}])
    : _ships = {
        for (final s in _list(data['ships']))
          if (JournalShip.tryFromJson(s) case final ship?
              when (s! as Map)['active'] != true)
            ship.id: ship,
      },
      _active =
          _list(data['ships'])
              .where((s) => s is Map && s['active'] == true)
              .map(JournalShip.tryFromJson)
              .firstOrNull ??
          JournalShip.tryFromJson(data['active']) ??
          // As version 1 kept it.
          (data['activeId'] is int
              ? JournalShip(
                  id: data['activeId'] as int,
                  type: '',
                  name: _text(data['activeName']),
                )
              : null),
      _sold = {
        if (data['sold'] case final Map<String, dynamic> sold)
          for (final e in sold.entries) int.parse(e.key): _time(e.value),
        if (data['sold'] case final List<Object?> sold)
          for (final s in sold.cast<Map<String, Object?>>())
            s['id']! as int: _time(s['at']),
      },
      _listedAt = _time(data['listedAt']),
      _modules = [
        for (final m in _list(data['modules'])) ?StoredModule.tryFromJson(m),
      ],
      _yard = data['yard'] as Map<String, dynamic>?,
      _carrierId = data['carrierId'] as int?,
      _carrierName = _text(data['carrierName']),
      _callsign = _text(data['callsign']),
      _system = _text(data['system']),
      _address = _text(data['address']),
      _systemAt = _time(data['systemAt']);

  static const tables = [
    StateTable('commander_fleet', {
      'listedAt': 'listed_at TEXT',
      'yard.MarketID': 'yard_market_id INTEGER',
      'yard.StarSystem': 'yard_system TEXT',
      'yard.SystemAddress': 'yard_address INTEGER',
      'yard.StationName': 'yard_station TEXT',
      'carrierId': 'carrier_id INTEGER',
      'carrierName': 'carrier_name TEXT',
      'callsign': 'carrier_callsign TEXT',
      'system': 'carrier_system TEXT',
      'address': 'carrier_address TEXT',
      'systemAt': 'carrier_at TEXT',
    }),
    StateTable(
      'commander_ship',
      {
        'id': 'ship_id INTEGER',
        'active': 'active BOOLEAN',
        'type': 'type TEXT',
        'at': 'at TEXT',
        'name': 'name TEXT',
        'ident': 'ident TEXT',
        'system': 'system TEXT',
        'station': 'station TEXT',
        'marketId': 'market_id INTEGER',
        'address': 'address TEXT',
        'value': 'value INTEGER',
        'hot': 'hot BOOLEAN',
        'transferPrice': 'transfer_price INTEGER',
        'transferSeconds': 'transfer_seconds INTEGER',
        'inTransit': 'in_transit BOOLEAN',
        'arrives': 'arrives TEXT',
      },
      at: 'ships',
      index: 'position',
    ),
    StateTable(
      'commander_sold_ship',
      {'id': 'ship_id INTEGER', 'at': 'at TEXT'},
      at: 'sold',
      index: 'position',
    ),
    StateTable(
      'commander_stored_module',
      {
        'name': 'name TEXT',
        'system': 'system TEXT',
        'station': 'station TEXT',
        'value': 'value INTEGER',
        'hot': 'hot BOOLEAN',
        'engineered': 'engineered BOOLEAN',
        'inTransit': 'in_transit BOOLEAN',
      },
      at: 'modules',
      index: 'position',
    ),
  ];

  /// The stored ships, without the one flown.
  final Map<int, JournalShip> _ships;
  JournalShip? _active;

  /// The ships sold since [_listedAt].
  final Map<int, DateTime?> _sold;

  /// When the game listed all stored ships.
  DateTime? _listedAt;
  List<StoredModule> _modules;
  Map<String, dynamic>? _yard;
  int? _carrierId;

  /// The commander's own carrier.
  int? get carrierId => _carrierId;
  String? _carrierName, _callsign, _system, _address;
  DateTime? _systemAt;

  Map<String, Object?> toJson() => {
    'ships': [
      if (_active case final ship?) {...ship.toJson(), 'active': true},
      for (final ship in _ships.values) ship.toJson(),
    ],
    if (_sold.isNotEmpty)
      'sold': [
        for (final e in _sold.entries)
          {'id': e.key, 'at': ?e.value?.toUtc().toIso8601String()},
      ],
    'listedAt': ?_listedAt?.toUtc().toIso8601String(),
    if (_modules.isNotEmpty) 'modules': [for (final m in _modules) m.toJson()],
    'yard': ?_yard,
    'carrierId': ?_carrierId,
    'carrierName': ?_carrierName,
    'callsign': ?_callsign,
    'system': ?_system,
    'address': ?_address,
    'systemAt': ?_systemAt?.toUtc().toIso8601String(),
  };

  static const events = {
    'LoadGame',
    'Loadout',
    'SetUserShipName',
    'StoredShips',
    'StoredModules',
    'ShipyardSwap',
    'ShipyardBuy',
    'ShipRedeemed',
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

  /// The ship flown last.
  JournalShip? get active => _active;

  /// All ships, the one flown first.
  List<JournalShip> get ships => [?_active, ..._ships.values];
  List<StoredModule> get modules => _modules;

  /// Whether [ship] is aboard the commander's carrier, whose position is
  /// known.
  bool isAboard(final JournalShip ship) =>
      _carrierId != null && ship.marketId == _carrierId && _system != null;

  bool isCallsign(final String station) =>
      station.trim().toUpperCase() == _callsign?.trim().toUpperCase();

  /// Where [ship] is; `null` if the journal does not tell.
  ShipPlace? placeOf(final JournalShip ship) {
    if (ship.id == _active?.id) return const ShipPlace(current: true);
    if (isAboard(ship)) {
      return ShipPlace(
        system: _system,
        address: _address,
        station: _callsign ?? ship.station,
      );
    }
    if (ship.system == null) return null;
    return ShipPlace(
      system: ship.system,
      address: ship.address,
      station: ship.station,
    );
  }

  /// Since when [placeOf] is so: a ship under way is there on arrival, one
  /// aboard the carrier since the carrier is.
  DateTime? placedAt(final JournalShip ship) {
    final at = ship.inTransit ? null : ship.arrives ?? ship.at;
    final moved = isAboard(ship) ? _systemAt : null;
    return at != null && moved != null && moved.isAfter(at) ? moved : at;
  }

  /// Whether the ship [id], unknown here but told by Frontier at [at], has
  /// been sold since.
  bool goneSince(final int id, final DateTime? at) {
    bool later(final DateTime? event) =>
        event != null && at != null && !Sourced.isNewer(at, event);
    // The list of the game leaves out only the ship flown.
    return later(_sold[id]) || _active != null && later(_listedAt);
  }

  void apply(final Map<String, dynamic> event) {
    final at = _time(event['timestamp']);
    final market = event['MarketID'];
    final system = _text(
      event['event'] == 'CarrierBuy' ? event['Location'] : event['StarSystem'],
    );
    final address = event['SystemAddress'];
    final shipId = event['ShipID'];
    switch (event['event']) {
      case 'LoadGame' || 'Loadout' || 'SetUserShipName':
        final type = _text(event['Ship']);
        if (shipId is! int || (type != null && isNoShip(type))) return;
        final known = _active?.id == shipId ? _active : _ships[shipId];
        final hull = event['HullValue'];
        final modules = event['ModulesValue'];
        _active = JournalShip(
          id: shipId,
          type: type ?? known?.type ?? '',
          at: at,
          name: _text(event['ShipName']) ?? _text(event['UserShipName']),
          ident: _text(event['ShipIdent']) ?? _text(event['UserShipId']),
          value: hull is int && modules is int ? hull + modules : known?.value,
          hot: event['Hot'] == null
              ? known?.hot ?? false
              : event['Hot'] == true,
        );
        _ships.remove(shipId);
        _sold.remove(shipId);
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
          _systemAt = null;
        }
        _carrierName = _text(event['Name']) ?? _carrierName;
        _callsign = _text(event['Callsign']) ?? _callsign;
        if (system != null) {
          _system = system;
          _address = address is int ? address.toString() : null;
          _systemAt = at;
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
            'StationName':
                ?_text(event['StationName_Localised']) ??
                _text(event['StationName']),
          };
          // Transfer times were to the station before.
          if (!same) {
            _ships.updateAll((_, ship) => ship.withoutTransfer());
          }
          // Docking or riding a carrier does not establish ownership.
          if (_carrierId == market) {
            _callsign ??= _text(event['StationName']);
            _address =
                _yard?['SystemAddress']?.toString() ??
                (system == _system ? _address : null);
            _system = system;
            _systemAt = at;
          }
        }
        if (event['event'] == 'StoredShips') _takeList(event, at);
      case 'StoredModules':
        final station = _text(event['StationName']);
        _modules = [
          for (final m in _list(event['Items']))
            if (m is Map && _text(m['Name']) != null)
              StoredModule(
                name: _text(m['Name_Localised']) ?? '${m['Name']}',
                system: m['InTransit'] == true
                    ? null
                    : _text(m['StarSystem']) ?? system,
                station: m['InTransit'] == true ? null : station,
                value: _int(m['BuyPrice']),
                hot: m['Hot'] == true,
                engineered: m['EngineerModifications'] != null,
                inTransit: m['InTransit'] == true,
              ),
        ];
      case 'ShipyardSwap' || 'ShipyardBuy':
        final old = event['StoreShipID'];
        final type = _text(event['StoreOldShip']);
        final here = _yard;
        final left = _active;
        if (old is int &&
            type != null &&
            market is int &&
            here?['MarketID'] == market) {
          final known = old == left?.id ? left : null;
          _ships[old] = JournalShip(
            id: old,
            type: type,
            at: at,
            name: known?.name,
            ident: known?.ident,
            value: known?.value,
            hot: known?.hot ?? false,
            marketId: market,
            system: _text(here?['StarSystem']),
            address: here?['SystemAddress']?.toString(),
            station: _text(here?['StationName']),
          );
        }
        _sell(event['SellShipID'], at);
        if (shipId is int && left?.id != shipId) {
          final taken = _ships.remove(shipId);
          _active = JournalShip(
            id: shipId,
            type: _text(event['ShipType']) ?? taken?.type ?? '',
            at: at,
            name: taken?.name,
            ident: taken?.ident,
            value: taken?.value,
            hot: taken?.hot ?? false,
          );
        } else if (old != null && old == left?.id) {
          // Bought: `Loadout` tells the new ship right after.
          _active = null;
        }
      case 'ShipRedeemed':
        // A pre-built ship, handed over at the shipyard the player is at.
        final id = event['NewShipID'];
        final type = _text(event['ShipType']);
        final here = _yard;
        if (id is! int || type == null || here == null) return;
        _ships[id] = JournalShip(
          id: id,
          type: type,
          at: at,
          marketId: _int(here['MarketID']),
          system: _text(here['StarSystem']),
          address: here['SystemAddress']?.toString(),
          station: _text(here['StationName']),
        );
        _sold.remove(id);
      case 'ShipyardSell' || 'SellShipOnRebuy':
        _sell(event['SellShipID'] ?? event['SellShipId'] ?? shipId, at);
      case 'ShipyardTransfer':
        final ship = _ships[shipId];
        if (ship == null) return;
        final seconds = _int(event['TransferTime']);
        final here = _yard?['MarketID'] == market ? _yard : null;
        final arrives = here == null || seconds == null
            ? null
            : at?.add(Duration(seconds: seconds));
        _ships[ship.id] = JournalShip(
          id: ship.id,
          type: ship.type,
          at: at,
          name: ship.name,
          ident: ship.ident,
          value: ship.value,
          hot: ship.hot,
          marketId: _int(here?['MarketID']),
          system: _text(here?['StarSystem']),
          address: here?['SystemAddress']?.toString(),
          station: _text(here?['StationName']),
          inTransit: arrives == null,
          arrives: arrives,
        );
    }
  }

  void _sell(final Object? id, final DateTime? at) {
    if (id is! int) return;
    _ships.remove(id);
    if (_active?.id == id) _active = null;
    _sold[id] = at;
  }

  /// `StoredShips`: all ships but the one flown.
  void _takeList(final Map<String, dynamic> event, final DateTime? at) {
    final before = Map.of(_ships);
    _ships.clear();
    _sold.clear();
    _listedAt = at;
    final here = {
      if (_yard?['MarketID'] == event['MarketID'] &&
          _yard?['StarSystem'] == event['StarSystem'])
        ...?_yard,
      ...event,
    };
    void add(final Object? raw, {required final bool local}) {
      if (raw is! Map) return;
      final id = _int(raw['ShipID']);
      final type = _text(raw['ShipType']);
      if (id == null || type == null) return;
      final known = before[id];
      final inTransit = raw['InTransit'] == true;
      // The list does not say where to: the transfer did.
      final transfer = inTransit && known?.arrives != null ? known : null;
      final place = local ? here : raw;
      _ships[id] = JournalShip(
        id: id,
        type: type,
        at: at,
        name: _text(raw['Name']),
        ident: known?.ident,
        system: transfer?.system ?? _text(place['StarSystem']),
        station:
            transfer?.station ?? (local ? _text(here['StationName']) : null),
        marketId:
            transfer?.marketId ??
            _int(local ? here['MarketID'] : raw['ShipMarketID']),
        address: transfer?.address ?? _int(place['SystemAddress'])?.toString(),
        value: _int(raw['Value']),
        hot: raw['Hot'] == true,
        transferPrice: _int(raw['TransferPrice']),
        transferSeconds: _int(raw['TransferTime']),
        inTransit: inTransit && transfer == null,
        arrives: transfer?.arrives,
      );
    }

    for (final ship in _list(event['ShipsHere'])) {
      add(ship, local: true);
    }
    for (final ship in _list(event['ShipsRemote'])) {
      add(ship, local: false);
    }
  }

  /// Forgets the carrier, which was decommissioned.
  /// Returns whether the carrier [market] was the one known.
  bool forgetCarrier(final int market) {
    if (_carrierId != market) return false;
    _carrierId = null;
    _carrierName = _callsign = _system = _address = null;
    _systemAt = null;
    return true;
  }

  /// The carrier and the stored ones of [ships] - by default as the journal
  /// alone tells. Resolve name-only reports only when the name is unambiguous
  /// in the local catalogue, given as [addresses]. An unknown address stays
  /// absent until more is known.
  List<FleetLocation> locations({
    final List<OwnedShip>? ships,
    final Map<String, String> addresses = const {},
  }) {
    final now = DateTime.now();
    return [
      if (_system case final system?)
        FleetLocation(
          system: system,
          address: _address ?? addresses[system],
          label: switch ([
            _carrierName,
            _callsign,
          ].whereType<String>().join(' · ')) {
            '' => '#$_carrierId',
            final label => label,
          },
          carrier: true,
        ),
      for (final ship in ships ?? Fleet.combine(journal: this).ships)
        if (ship.system case final system?
            when !ship.current && !ship.travelling(now))
          FleetLocation(
            system: system,
            address: ship.address ?? addresses[system],
            station: ship.station,
            label: [?ship.name.shown, shipTypeName(ship.type)].join(' · '),
          ),
    ];
  }
}
