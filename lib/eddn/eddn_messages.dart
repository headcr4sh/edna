/// Turns journal events into messages for EDDN, the Elite Dangerous Data
/// Network (https://github.com/EDCD/EDDN): what each schema wants, without
/// what is personal, and with the location EDDN asks for where the event
/// lacks it.
library;

/// The schemas E.D.N.A. sends to, and the journal events (and companion files)
/// each is made from.
abstract final class EddnSchema {
  static const String base = 'https://eddn.edcd.io/schemas/';

  /// FSDJump, Location, CarrierJump, Docked, Scan, SAASignalsFound.
  static const String journal = '${base}journal/1';

  /// `Market.json`.
  static const String commodity = '${base}commodity/3';

  /// `Outfitting.json`.
  static const String outfitting = '${base}outfitting/2';

  /// `Shipyard.json`.
  static const String shipyard = '${base}shipyard/2';

  /// `NavRoute.json`.
  static const String navRoute = '${base}navroute/1';

  static const String fssDiscoveryScan = '${base}fssdiscoveryscan/1';
  static const String fssAllBodiesFound = '${base}fssallbodiesfound/1';
  static const String fssBodySignals = '${base}fssbodysignals/1';
  static const String scanBaryCentre = '${base}scanbarycentre/1';
  static const String navBeaconScan = '${base}navbeaconscan/1';
  static const String codexEntry = '${base}codexentry/1';
  static const String approachSettlement = '${base}approachsettlement/1';
  static const String dockingGranted = '${base}dockinggranted/1';
  static const String dockingDenied = '${base}dockingdenied/1';
}

/// One message for EDDN: the schema and the `message` part. The envelope
/// (`$schemaRef`, `header`) is added when it is sent.
typedef EddnMessage = ({String schema, Map<String, dynamic> message});

/// Fields of the journal schema which are personal or say nothing about the
/// galaxy, removed from every journal event (from the schema's README).
const Set<String> _journalPersonal = {
  'ActiveFine',
  'CockpitBreach',
  'BoostUsed',
  'FuelLevel',
  'FuelUsed',
  'JumpDist',
  'Latitude',
  'Longitude',
  'Wanted',
};

/// What the player thinks of a faction, removed from `Factions[]`.
const Set<String> _factionPersonal = {
  'HappiestSystem',
  'HomeSystem',
  'MyReputation',
  'SquadronFaction',
};

/// Follows the journal and makes the EDDN messages of its events.
///
/// It knows where the player is - system name, address and position - so that
/// events which lack them (e.g. `Docked` has no `StarPos`, `NavBeaconScan` no
/// system name) can be completed. An event of another system than the one it
/// knows is not completed but left out: EDDN must not get a wrong position.
class EddnMessageBuilder {
  String? _system;
  int? _address;
  List<num>? _position;
  bool? _horizons;
  bool? _odyssey;

  /// The version and build of the game, for the header; `null` until the
  /// journal told.
  String? gameVersion;
  String? gameBuild;

  /// The commander of the journal, see `EddnUpload` for the uploader id.
  String? commander;

  /// Whether the game is a beta: nothing of it goes to EDDN.
  bool get isBeta => gameVersion?.toLowerCase().contains('beta') ?? false;

  /// Whether the game is the legacy one (Horizons 3.8, before 4.0): its data
  /// is not sent either.
  bool get isLegacy {
    final v = gameVersion;
    if (v == null) return false;
    final major = int.tryParse(v.split('.').first);
    return major != null && major < 4;
  }

  void clear() {
    _system = _address = _position = null;
    _horizons = _odyssey = null;
    gameVersion = gameBuild = commander = null;
  }

  /// Takes [json] - with the content of its companion file - into account
  /// and returns the messages it makes; none for most events.
  List<EddnMessage> apply(
    final Map<String, dynamic> json, {
    final Map<String, dynamic>? companion,
  }) {
    _track(json);
    final event = json['event'];
    return [
      ?switch (event) {
        'FSDJump' ||
        'Location' ||
        'CarrierJump' ||
        'Docked' ||
        'Scan' ||
        'SAASignalsFound' => _journal(json),
        'Market' => _commodity(json, companion),
        'Outfitting' => _outfitting(json, companion),
        'Shipyard' => _shipyard(json, companion),
        'NavRoute' => _navRoute(json, companion),
        'FSSDiscoveryScan' => _located(
          EddnSchema.fssDiscoveryScan,
          json,
          nameKey: 'SystemName',
          drop: const {'Progress'},
        ),
        'FSSAllBodiesFound' => _located(
          EddnSchema.fssAllBodiesFound,
          json,
          nameKey: 'SystemName',
        ),
        'FSSBodySignals' => _located(EddnSchema.fssBodySignals, json),
        'ScanBaryCentre' => _located(EddnSchema.scanBaryCentre, json),
        'NavBeaconScan' => _located(EddnSchema.navBeaconScan, json),
        'CodexEntry' => _located(
          EddnSchema.codexEntry,
          json,
          nameKey: 'System',
          drop: const {'IsNewEntry', 'NewTraitsDiscovered'},
        ),
        'ApproachSettlement'
            when json['Latitude'] is num && json['Longitude'] is num =>
          _located(EddnSchema.approachSettlement, json),
        'DockingGranted' => _plain(EddnSchema.dockingGranted, json),
        'DockingDenied' => _plain(EddnSchema.dockingDenied, json),
        _ => null,
      },
    ];
  }

  void _track(final Map<String, dynamic> json) {
    switch (json['event']) {
      case 'Fileheader':
        gameVersion = _str(json['gameversion']);
        gameBuild = _str(json['build']);
      case 'LoadGame':
        gameVersion = _str(json['gameversion']) ?? gameVersion;
        gameBuild = _str(json['build']) ?? gameBuild;
        commander = _str(json['Commander']) ?? commander;
        _horizons = json['Horizons'] is bool ? json['Horizons'] as bool : null;
        _odyssey = json['Odyssey'] is bool ? json['Odyssey'] as bool : null;
      case 'Commander':
        commander = _str(json['Name']) ?? commander;
      case 'Location' || 'FSDJump' || 'CarrierJump':
        _system = _str(json['StarSystem']);
        _address = json['SystemAddress'] is int
            ? json['SystemAddress'] as int
            : null;
        _position = _pos(json['StarPos']);
    }
  }

  /// Whether the event is of the system the player is known to be in.
  bool _here(final Map<String, dynamic> json, {final String? nameKey}) {
    final address = json['SystemAddress'];
    if (address is int && _address != null) return address == _address;
    final name = nameKey == null ? null : json[nameKey];
    if (name is String && _system != null) return name == _system;
    return address == null && name == null && _address != null;
  }

  Map<String, dynamic> _gameFlags() => {
    'horizons': ?_horizons,
    'odyssey': ?_odyssey,
  };

  EddnMessage? _journal(final Map<String, dynamic> json) {
    final event = json['event'] as String;
    // A jump or a location brings its own system; the rest are completed.
    final own =
        event == 'FSDJump' || event == 'Location' || event == 'CarrierJump';
    if (!own && !_here(json, nameKey: 'StarSystem')) return null;
    final message = _clean(json, drop: _journalPersonal);
    final factions = message['Factions'];
    if (factions is List) {
      message['Factions'] = [
        for (final f in factions)
          if (f is Map)
            {
              for (final e in f.entries)
                if (!_factionPersonal.contains(e.key)) e.key as String: e.value,
            },
      ];
    }
    message
      ..putIfAbsent('StarSystem', () => _system)
      ..putIfAbsent('SystemAddress', () => _address)
      ..putIfAbsent('StarPos', () => _position)
      ..addAll(_gameFlags());
    if (message['StarSystem'] == null ||
        message['SystemAddress'] == null ||
        message['StarPos'] == null) {
      return null;
    }
    return (schema: EddnSchema.journal, message: message);
  }

  /// An event of a schema which wants the system: completed with name,
  /// address and position of the system the player is in.
  EddnMessage? _located(
    final String schema,
    final Map<String, dynamic> json, {
    final String nameKey = 'StarSystem',
    final Set<String> drop = const {},
  }) {
    if (!_here(json, nameKey: nameKey)) return null;
    if (_system == null || _address == null || _position == null) return null;
    final message = _clean(json, drop: drop)
      ..putIfAbsent(nameKey, () => _system)
      ..putIfAbsent('SystemAddress', () => _address)
      ..['StarPos'] = _position
      ..addAll(_gameFlags());
    return (schema: schema, message: message);
  }

  /// An event which needs no system: only cleaned.
  EddnMessage _plain(final String schema, final Map<String, dynamic> json) =>
      (schema: schema, message: _clean(json)..addAll(_gameFlags()));

  /// The market of `Market.json`, if it is the one of the event.
  EddnMessage? _commodity(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? file,
  ) {
    final market = _sameMarket(json, file);
    if (market == null) return null;
    final items = market['Items'];
    if (items is! List) return null;
    final commodities = [
      for (final i in items)
        if (i is Map && _str(i['Name']) != null && !_nonMarketable(i))
          {
            'name': _symbol(i['Name'] as String),
            'meanPrice': _int(i['MeanPrice']) ?? 0,
            'buyPrice': _int(i['BuyPrice']) ?? 0,
            'stock': _int(i['Stock']) ?? 0,
            'stockBracket': i['StockBracket'] is int ? i['StockBracket'] : '',
            'sellPrice': _int(i['SellPrice']) ?? 0,
            'demand': _int(i['Demand']) ?? 0,
            'demandBracket': i['DemandBracket'] is int
                ? i['DemandBracket']
                : '',
          },
    ];
    if (commodities.isEmpty) return null;
    return (
      schema: EddnSchema.commodity,
      message: {
        'systemName': market['StarSystem'],
        'stationName': market['StationName'],
        'marketId': market['MarketID'],
        'timestamp': market['timestamp'] ?? json['timestamp'],
        'stationType': ?_str(market['StationType']),
        'carrierDockingAccess': ?_str(market['CarrierDockingAccess']),
        'commodities': commodities,
        ..._gameFlags(),
      },
    );
  }

  /// The modules of `Outfitting.json` EDDN takes: weapons, utilities,
  /// internals and armour - not the planetary approach suite.
  EddnMessage? _outfitting(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? file,
  ) {
    final station = _sameMarket(json, file);
    if (station == null) return null;
    final items = station['Items'];
    if (items is! List) return null;
    final modules = <String>[
      for (final i in items)
        if (i is Map && i['Name'] is String)
          if ((i['Name'] as String).toLowerCase() case final name
              when (name.startsWith('hpt_') ||
                      name.startsWith('int_') ||
                      name.contains('_armour_')) &&
                  !name.startsWith('int_planetapproachsuite'))
            i['Name'] as String,
    ];
    if (modules.isEmpty) return null;
    return (
      schema: EddnSchema.outfitting,
      message: {
        'systemName': station['StarSystem'],
        'stationName': station['StationName'],
        'marketId': station['MarketID'],
        'timestamp': station['timestamp'] ?? json['timestamp'],
        'modules': modules,
        ..._gameFlags(),
      },
    );
  }

  /// The ships of `Shipyard.json`.
  EddnMessage? _shipyard(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? file,
  ) {
    final yard = _sameMarket(json, file);
    if (yard == null) return null;
    final prices = yard['PriceList'];
    if (prices is! List) return null;
    final ships = [
      for (final p in prices)
        if (p is Map && p['ShipType'] is String) p['ShipType'] as String,
    ];
    if (ships.isEmpty) return null;
    return (
      schema: EddnSchema.shipyard,
      message: {
        'systemName': yard['StarSystem'],
        'stationName': yard['StationName'],
        'marketId': yard['MarketID'],
        'timestamp': yard['timestamp'] ?? json['timestamp'],
        'ships': ships,
        if (yard['AllowCobraMkIV'] is bool)
          'allowCobraMkIV': yard['AllowCobraMkIV'],
        ..._gameFlags(),
      },
    );
  }

  /// The plotted route of `NavRoute.json` (or of the event itself).
  EddnMessage? _navRoute(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? file,
  ) {
    final route = json['Route'] is List
        ? json['Route'] as List
        : file?['Route'] is List
        ? file!['Route'] as List
        : null;
    if (route == null || route.isEmpty) return null;
    final stops = [
      for (final s in route)
        if (s is Map &&
            s['StarSystem'] is String &&
            s['SystemAddress'] is int &&
            _pos(s['StarPos']) != null &&
            s['StarClass'] is String)
          {
            'StarSystem': s['StarSystem'],
            'SystemAddress': s['SystemAddress'],
            'StarPos': s['StarPos'],
            'StarClass': s['StarClass'],
          },
    ];
    if (stops.length != route.length) return null;
    return (
      schema: EddnSchema.navRoute,
      message: {
        'timestamp': json['timestamp'],
        'event': 'NavRoute',
        'Route': stops,
        ..._gameFlags(),
      },
    );
  }

  /// [file] if it is of the market of the event [json] and complete.
  static Map<String, dynamic>? _sameMarket(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? file,
  ) {
    if (file == null) return null;
    if (file['MarketID'] is! int || file['MarketID'] != json['MarketID']) {
      return null;
    }
    if (file['StarSystem'] is! String || file['StationName'] is! String) {
      return null;
    }
    return file;
  }

  static bool _nonMarketable(final Map<dynamic, dynamic> item) {
    final category = '${item['Category'] ?? ''}'.toLowerCase();
    return category.contains('nonmarketable');
  }

  /// `$gold_name;` → `gold`.
  static String _symbol(final String name) {
    var s = name;
    if (s.startsWith(r'$')) s = s.substring(1);
    if (s.endsWith('_name;')) s = s.substring(0, s.length - '_name;'.length);
    return s.toLowerCase();
  }

  /// A copy of [json] without `*_Localised` keys (at any depth) and the keys
  /// of [drop].
  static Map<String, dynamic> _clean(
    final Map<String, dynamic> json, {
    final Set<String> drop = const {},
  }) => {
    for (final e in json.entries)
      if (!e.key.endsWith('_Localised') && !drop.contains(e.key))
        e.key: _cleanValue(e.value),
  };

  static Object? _cleanValue(final Object? v) => switch (v) {
    final Map<dynamic, dynamic> m => {
      for (final e in m.entries)
        if (!'${e.key}'.endsWith('_Localised'))
          '${e.key}': _cleanValue(e.value),
    },
    final List<dynamic> l => [for (final x in l) _cleanValue(x)],
    _ => v,
  };

  static String? _str(final Object? v) =>
      v is String && v.isNotEmpty ? v : null;

  static int? _int(final Object? v) => v is num ? v.toInt() : null;

  static List<num>? _pos(final Object? v) =>
      v is List && v.length == 3 && v.every((c) => c is num)
      ? [for (final c in v) c as num]
      : null;
}
