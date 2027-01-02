/// Turns journal events into messages for EDDN, the Elite Dangerous Data
/// Network (https://github.com/EDCD/EDDN): what each schema wants, without
/// what is personal, and with the location EDDN asks for where the event
/// lacks it.
library;

import 'dart:math' as math;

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

  /// Runs of `FSSSignalDiscovered`, see `EddnMessageBuilder`.
  static const String fssSignalDiscovered = '${base}fsssignaldiscovered/1';

  /// `FCMaterials.json`.
  static const String fcMaterials = '${base}fcmaterials_journal/1';
}

/// One message for EDDN: the schema and the `message` part. The envelope
/// (`$schemaRef`, `header`) is added when it is sent.
typedef EddnMessage = ({String schema, Map<String, dynamic> message});

/// A system whose name, address and position the journal told.
typedef KnownSystem = ({String name, int address, List<num> position});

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
/// system name) can be completed. Events of another system are completed
/// from the systems the journal gave the position of lately (see [known]);
/// an event of a system it knows nothing of is left out: EDDN must not get
/// a wrong position.
class EddnMessageBuilder {
  String? _system;
  int? _address;
  List<num>? _position;

  /// The systems the journal told the position of - jumps, locations and the
  /// plotted route - by address. Only those within [cacheRadius] of the
  /// player are kept, and those of the plotted route: what lies farther is
  /// not where the next events come from.
  final Map<int, KnownSystem> _known = {};

  /// The addresses of the plotted route, kept whatever their distance.
  Set<int> _route = const {};

  /// The radius of the sphere around the player within which systems are
  /// kept, in ly: a few hundred jumps of a well-fitted ship.
  static const double cacheRadius = 1000;

  /// The systems known, for tests and the documentation.
  Map<int, KnownSystem> get known => Map.unmodifiable(_known);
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

  /// The mode of the game as `GameModeChange` (game 4.5) told it: `MainGame`,
  /// `Operation` or `ProvingGrounds` (CQC); `null` before it did, as in older
  /// journals.
  String? gameMode;

  /// Whether the player is in an instance of its own - an Operation or CQC,
  /// or a mode E.D.N.A. does not know: what happens there is not the
  /// galaxy, nothing of it goes to EDDN (as in EDDI).
  bool get isIsolated => gameMode != null && gameMode != 'MainGame';

  Map<String, Object?> toJson() => {
    'system': ?_system,
    'address': ?_address,
    'position': ?_position,
    'known': [
      for (final k in _known.values) [k.address, k.name, ...k.position],
    ],
    'route': [..._route],
    'horizons': ?_horizons,
    'odyssey': ?_odyssey,
    'version': ?gameVersion,
    'build': ?gameBuild,
    'commander': ?commander,
    'mode': ?gameMode,
    'signals': _signals,
  };

  void restore(final Object? json) {
    clear();
    final saved = json! as Map;
    _system = saved['system'] as String?;
    _address = saved['address'] as int?;
    _position = (saved['position'] as List?)?.cast();
    for (final k in (saved['known'] as List).cast<List<Object?>>()) {
      final address = k[0]! as int;
      _known[address] = (
        address: address,
        name: k[1]! as String,
        position: k.sublist(2).cast(),
      );
    }
    _route = {...(saved['route'] as List).cast<int>()};
    _horizons = saved['horizons'] as bool?;
    _odyssey = saved['odyssey'] as bool?;
    gameVersion = saved['version'] as String?;
    gameBuild = saved['build'] as String?;
    commander = saved['commander'] as String?;
    gameMode = saved['mode'] as String?;
    _signals
      ..clear()
      ..addAll((saved['signals'] as List).cast());
  }

  /// Whether a run of signals waits for its end.
  bool get hasSignals => _signals.isNotEmpty;

  void clear() {
    gameMode = null;
    _system = _address = _position = null;
    _known.clear();
    _route = const {};
    _horizons = _odyssey = null;
    gameVersion = gameBuild = commander = null;
  }

  /// Takes [json] - with the content of its companion file - into account
  /// and returns the messages it makes; none for most events.
  List<EddnMessage> apply(
    final Map<String, dynamic> json, {
    final Map<String, dynamic>? companion,
  }) {
    _track(json, companion);
    final event = json['event'];
    if (event == 'FSSSignalDiscovered') {
      _signals.add(json);
      return const [];
    }
    // Any other event ends a run of signals: a jump or location names their
    // system (Odyssey writes the signals before it), anything else leaves
    // the system the player is in.
    final signals = _signals.isEmpty ? null : _signalRun();
    return [
      ?signals,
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
        // The body MUST come from `Status.json`, checked against the
        // journal; E.D.N.A. does not track it, so none is sent.
        'CodexEntry' => _located(
          EddnSchema.codexEntry,
          json,
          nameKey: 'System',
          drop: const {
            'IsNewEntry',
            'NewTraitsDiscovered',
            'BodyName',
            'BodyID',
          },
        ),
        'ApproachSettlement'
            when json['Latitude'] is num && json['Longitude'] is num =>
          _located(EddnSchema.approachSettlement, json),
        'FCMaterials' => _fcMaterials(json, companion),
        'DockingGranted' => _plain(EddnSchema.dockingGranted, json),
        'DockingDenied' => _plain(EddnSchema.dockingDenied, json),
        _ => null,
      },
    ];
  }

  void _track(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? companion,
  ) {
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
        // A new session of the game starts in the galaxy.
        gameMode = null;
      case 'GameModeChange':
        final mode = _str(json['GameMode']);
        if (mode == gameMode) break;
        gameMode = mode;
        // Where the player was in one mode says nothing of the other.
        _system = _address = _position = null;
        _signals.clear();
      case 'Commander':
        commander = _str(json['Name']) ?? commander;
      case 'Location' || 'FSDJump' || 'CarrierJump':
        _system = _str(json['StarSystem']);
        _address = json['SystemAddress'] is int
            ? json['SystemAddress'] as int
            : null;
        _position = _pos(json['StarPos']);
        _remember(json);
        _prune();
      case 'NavRoute':
        final route = json['Route'] is List
            ? json['Route'] as List
            : companion?['Route'] is List
            ? companion!['Route'] as List
            : null;
        if (route == null) break;
        final stops = [
          for (final s in route)
            if (s is Map<String, dynamic>) ?_remember(s),
        ];
        _route = {for (final k in stops) k.address};
      case 'NavRouteClear':
        _route = const {};
        _prune();
    }
  }

  /// Keeps the system of [json] - with `StarSystem`, `SystemAddress` and
  /// `StarPos` - in [_known]; returns it, `null` if something is missing.
  KnownSystem? _remember(final Map<String, dynamic> json) {
    final name = _str(json['StarSystem']);
    final address = json['SystemAddress'];
    final position = _pos(json['StarPos']);
    if (name == null || address is! int || position == null) return null;
    return _known[address] = (name: name, address: address, position: position);
  }

  /// Forgets the systems outside the sphere of [cacheRadius] around the
  /// player, but for those of the plotted route.
  void _prune() {
    final here = _position;
    if (here == null) return;
    _known.removeWhere(
      (final address, final s) =>
          !_route.contains(address) &&
          _distance(here, s.position) > cacheRadius,
    );
  }

  static double _distance(final List<num> a, final List<num> b) {
    var sum = 0.0;
    for (var i = 0; i < 3; i++) {
      sum += (a[i] - b[i]) * (a[i] - b[i]);
    }
    return math.sqrt(sum);
  }

  /// The system the event is of: the one the player is in, or one of
  /// [_known]; `null` if it cannot be told for sure.
  KnownSystem? _systemOf(
    final Map<String, dynamic> json, {
    final String? nameKey,
  }) {
    final address = json['SystemAddress'];
    final name = nameKey == null ? null : _str(json[nameKey]);
    final current = _system == null || _address == null || _position == null
        ? null
        : (name: _system!, address: _address!, position: _position!);
    final KnownSystem? found;
    if (address is int) {
      found = address == current?.address ? current : _known[address];
    } else if (name != null) {
      found = name == current?.name ? current : null;
    } else {
      found = current;
    }
    // A name which does not go with the address: better nothing.
    if (found != null && name != null && name != found.name) return null;
    return found;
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
    final system = own ? null : _systemOf(json, nameKey: 'StarSystem');
    if (!own && system == null) return null;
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
    if (system != null) {
      message
        ..putIfAbsent('StarSystem', () => system.name)
        ..putIfAbsent('SystemAddress', () => system.address)
        ..putIfAbsent('StarPos', () => system.position);
    }
    message.addAll(_gameFlags());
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
    final system = _systemOf(json, nameKey: nameKey);
    if (system == null) return null;
    final message = _clean(json, drop: drop)
      ..putIfAbsent(nameKey, () => system.name)
      ..putIfAbsent('SystemAddress', () => system.address)
      ..['StarPos'] = system.position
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
            if (_statusFlags(i) case final flags when flags.isNotEmpty)
              'statusFlags': flags,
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
        'carrierDockingAccess': ?_str(market['CarrierDockingAccess']),
        'commodities': commodities,
        ..._gameFlags(),
      },
    );
  }

  /// The modules of `Outfitting.json` EDDN takes: weapons, utilities,
  /// internals and armour - not the planetary approach suite itself.
  EddnMessage? _outfitting(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? file,
  ) {
    final station = _sameMarket(json, file);
    if (station == null) return null;
    final items = station['Items'];
    if (items is! List) return null;
    final modules = <String>{
      for (final i in items)
        if (i is Map && i['Name'] is String)
          if ((i['Name'] as String).toLowerCase() case final name
              when (name.startsWith('hpt_') ||
                      name.startsWith('int_') ||
                      name.contains('_armour_')) &&
                  name != 'int_planetapproachsuite')
            i['Name'] as String,
    }.toList();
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
    final ships = {
      for (final p in prices)
        if (p is Map && p['ShipType'] is String) p['ShipType'] as String,
    }.toList();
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

  /// `FSSSignalDiscovered` events waiting for the end of their run.
  final List<Map<String, dynamic>> _signals = [];

  /// The run of [_signals] as one message, in the system the player is in
  /// now: signals of another system, and runs with a mission target, are
  /// left out.
  EddnMessage? _signalRun() {
    final run = List.of(_signals);
    _signals.clear();
    if (run.any((s) => s['USSType'] == r'$USS_Type_MissionTarget;')) {
      return null;
    }
    if (_system == null || _address == null || _position == null) return null;
    final signals = [
      for (final s in run)
        if (s['SystemAddress'] == _address && _str(s['SignalName']) != null)
          _clean(s, drop: const {'event', 'SystemAddress', 'TimeRemaining'}),
    ];
    if (signals.isEmpty) return null;
    return (
      schema: EddnSchema.fssSignalDiscovered,
      message: {
        'event': 'FSSSignalDiscovered',
        'timestamp': signals.first['timestamp'],
        'SystemAddress': _address,
        'StarSystem': _system,
        'StarPos': _position,
        'signals': signals,
        ..._gameFlags(),
      },
    );
  }

  /// The materials of a fleet carrier's bar, from `FCMaterials.json`.
  EddnMessage? _fcMaterials(
    final Map<String, dynamic> json,
    final Map<String, dynamic>? file,
  ) {
    if (file == null ||
        file['MarketID'] is! int ||
        file['MarketID'] != json['MarketID'] ||
        file['CarrierName'] is! String ||
        file['CarrierID'] is! String ||
        file['Items'] is! List) {
      return null;
    }
    return (
      schema: EddnSchema.fcMaterials,
      message: {
        'timestamp': file['timestamp'] ?? json['timestamp'],
        'event': 'FCMaterials',
        'MarketID': file['MarketID'],
        'CarrierName': file['CarrierName'],
        'CarrierID': file['CarrierID'],
        'Items': [
          for (final i in file['Items'] as List)
            if (i is Map<String, dynamic>) _clean(i),
        ],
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

  /// What `Market.json` says of an item besides prices: `Producer`,
  /// `Consumer`, `Rare`.
  static List<String> _statusFlags(final Map<dynamic, dynamic> item) => [
    for (final flag in const ['Producer', 'Consumer', 'Rare'])
      if (item[flag] == true) flag,
  ];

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
