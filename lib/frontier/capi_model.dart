/// What the Frontier Companion API (CAPI) tells, as E.D.N.A. shows it: the
/// fleet, the fleet carrier and the community goals of the commander. See
/// `CapiService`.
library;

import 'package:edna/station/station_services.dart'
    show OutfittingItem, ShipyardItem;
import 'package:edna/cargo/cargo_model.dart' show commoditySymbol;

/// One ship of the fleet (CAPI `/profile`, `ships`).
final class CapiShip {
  const CapiShip({
    required this.id,
    required this.type,
    this.name,
    this.ident,
    this.system,
    this.station,
    this.value,
    this.current = false,
  });

  final int id;

  /// The game's name of the type, e.g. `Krait_MkII`; see [shipTypeName].
  final String type;

  /// The name the player gave it.
  final String? name;
  final String? ident;

  /// Where it is stored (or is, for the current ship).
  final String? system;
  final String? station;

  /// What it is worth with its modules, in credits.
  final int? value;

  /// Whether the player flies it.
  final bool current;

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'name': ?name,
    'ident': ?ident,
    'system': ?system,
    'station': ?station,
    'value': ?value,
    if (current) 'current': true,
  };

  static CapiShip? tryFromJson(final Object? json) {
    if (json is! Map || json['id'] is! int || json['type'] is! String) {
      return null;
    }
    return CapiShip(
      id: json['id'] as int,
      type: json['type'] as String,
      name: _str(json['name']),
      ident: _str(json['ident']),
      system: _str(json['system']),
      station: _str(json['station']),
      value: json['value'] is int ? json['value'] as int : null,
      current: json['current'] == true,
    );
  }

  /// One entry of `ships` of CAPI `/profile`.
  static CapiShip? fromCapi(final Object? json, {final int? currentId}) {
    if (json is! Map) return null;
    final id = _int(json['id']);
    final type = _str(json['name']);
    if (id == null || type == null) return null;
    final value = json['value'];
    final system = json['starsystem'];
    final station = json['station'];
    return CapiShip(
      id: id,
      type: type,
      name: _str(json['shipName']),
      ident: _str(json['shipID']),
      system: system is Map ? _str(system['name']) : null,
      station: station is Map ? _str(station['name']) : null,
      value: value is Map ? _int(value['total']) : null,
      current: id == currentId,
    );
  }
}

/// The fleet carrier of the commander (CAPI `/fleetcarrier`).
final class CapiCarrier {
  const CapiCarrier({
    required this.marketId,
    this.system,
    this.fuel,
    this.balance,
    this.freeSpace,
    this.cargo = const {},
    this.cargoAt,
  });

  final String? system;

  /// Tritium in the depot, in tons.
  final int? fuel;

  /// Credits in the bank of the carrier, which also change through trade.
  final int? balance;

  /// Free space in the hold, in tons.
  final int? freeSpace;

  /// The market id of the carrier: its `MarketID` in the journal.
  final int marketId;

  /// Tons in the hold by commodity symbol (see `commoditySymbol`), mission
  /// cargo left out.
  final Map<String, int> cargo;

  /// When CAPI told [cargo].
  final DateTime? cargoAt;

  Map<String, Object?> toJson() => {
    'system': ?system,
    'fuel': ?fuel,
    'balance': ?balance,
    'freeSpace': ?freeSpace,
    'marketId': marketId,
    if (cargo.isNotEmpty) 'cargo': cargo,
    'cargoAt': ?cargoAt?.toUtc().toIso8601String(),
  };

  static CapiCarrier? tryFromJson(final Object? json) {
    if (json is! Map || json['marketId'] is! int) return null;
    int? i(final String k) => json[k] is int ? json[k] as int : null;
    return CapiCarrier(
      system: _str(json['system']),
      fuel: i('fuel'),
      balance: i('balance'),
      freeSpace: i('freeSpace'),
      marketId: json['marketId'] as int,
      cargo: {
        if (json['cargo'] is Map)
          for (final e in (json['cargo'] as Map).entries)
            if (e.key is String && e.value is int)
              e.key as String: e.value as int,
      },
      cargoAt: DateTime.tryParse('${json['cargoAt']}'),
    );
  }

  /// The answer of CAPI `/fleetcarrier`, fetched [at]; `null` without a
  /// carrier.
  static CapiCarrier? fromCapi(final Object? json, {final DateTime? at}) {
    if (json is! Map) return null;
    final market = json['market'];
    final id = market is Map ? _int(market['id']) : null;
    if (id == null) return null;
    final finance = json['finance'];
    final capacity = json['capacity'];
    final cargo = <String, int>{};
    if (json['cargo'] is List) {
      for (final c in json['cargo'] as List) {
        if (c is! Map || c['mission'] == true) continue;
        final name = _str(c['commodity']);
        final tons = _int(c['qty']);
        if (name == null || tons == null || tons <= 0) continue;
        final symbol = commoditySymbol(name);
        cargo[symbol] = (cargo[symbol] ?? 0) + tons;
      }
    }
    return CapiCarrier(
      marketId: id,
      system: _str(json['currentStarSystem']),
      fuel: _int(json['fuel']),
      balance:
          _int(json['balance']) ??
          (finance is Map ? _int(finance['bankBalance']) : null),
      freeSpace: capacity is Map ? _int(capacity['freeSpace']) : null,
      cargo: cargo,
      cargoAt: json['cargo'] is List ? at : null,
    );
  }
}

/// A community goal the commander joined (CAPI `/communitygoals`).
final class CapiGoal {
  const CapiGoal({
    required this.title,
    this.system,
    this.station,
    this.expiry,
    this.tier,
    this.contribution,
    this.percentile,
  });

  final String title;
  final String? system;
  final String? station;
  final DateTime? expiry;
  final int? tier;

  /// What the commander contributed, and the top percentage band they are in.
  final int? contribution;
  final int? percentile;

  Map<String, Object?> toJson() => {
    'title': title,
    'system': ?system,
    'station': ?station,
    'expiry': ?expiry?.toUtc().toIso8601String(),
    'tier': ?tier,
    'contribution': ?contribution,
    'percentile': ?percentile,
  };

  static CapiGoal? tryFromJson(final Object? json) {
    if (json is! Map || json['title'] is! String) return null;
    return CapiGoal(
      title: json['title'] as String,
      system: _str(json['system']),
      station: _str(json['station']),
      expiry: DateTime.tryParse('${json['expiry']}'),
      tier: json['tier'] is int ? json['tier'] as int : null,
      contribution: json['contribution'] is int
          ? json['contribution'] as int
          : null,
      percentile: json['percentile'] is int ? json['percentile'] as int : null,
    );
  }

  /// The goals in an answer of CAPI `/communitygoals`. Its layout is not
  /// documented: goals are looked for in a list at the top or in any list
  /// value, and read with the names the journal's `CommunityGoal` uses, too.
  static List<CapiGoal> listFromCapi(final Object? json) {
    final candidates = <Object?>[
      if (json is List) ...json,
      if (json is Map)
        for (final v in json.values)
          if (v is List) ...v else if (v is Map) ...v.values,
    ];
    return [
      for (final g in candidates)
        if (g is Map)
          if (_str(g['title']) ?? _str(g['Title']) case final title?)
            CapiGoal(
              title: title,
              system: _str(g['starsystem_name']) ?? _str(g['SystemName']),
              station: _str(g['market_name']) ?? _str(g['MarketName']),
              expiry: _time(g['expiry'] ?? g['Expiry']),
              tier:
                  _int(g['tier'] ?? g['current_tier']) ??
                  _tierOf(g['TierReached']),
              contribution: _int(
                g['player_contribution'] ?? g['PlayerContribution'],
              ),
              percentile: _int(
                g['player_percentile_band'] ?? g['PlayerPercentileBand'],
              ),
            ),
    ];
  }
}

/// How far CAPI could be asked.
enum CapiStatus {
  /// Nobody is logged in at Frontier on this server.
  notLoggedIn,

  /// Being asked.
  loading,

  /// Answered.
  ok,

  /// Frontier's servers are down or in maintenance.
  unavailable,
}

/// Everything of CAPI the pages show - the `capi` state section.
final class CapiState {
  const CapiState({
    this.status = CapiStatus.notLoggedIn,
    this.commander,
    this.credits,
    this.ships = const [],
    this.carrier,
    this.noCarrier = false,
    this.goals = const [],
    this.updated,
    this.squadron,
    this.noSquadron = false,
  });

  final CapiStatus status;

  /// The commander of the Frontier account.
  final String? commander;
  final int? credits;

  /// The fleet, the current ship first.
  final List<CapiShip> ships;
  final CapiCarrier? carrier;

  /// CAPI said that the commander has no fleet carrier. Without [carrier]
  /// and this, whether they own one is not known: CAPI was not asked yet,
  /// or did not answer.
  final bool noCarrier;
  final List<CapiGoal> goals;

  /// When Frontier answered with the profile ([ships], [credits]), which may
  /// be earlier than it was read: from the cache.
  final DateTime? updated;

  /// The name of the squadron the commander belongs to, as CAPI
  /// `/squadron` gives it; [noSquadron] when it answered with nothing. The
  /// answer is not documented: only its `name` is read, see
  /// `doc/frontier.md`.
  final String? squadron;
  final bool noSquadron;

  CapiState copyWith({
    final CapiStatus? status,
    final String? commander,
    final int? credits,
    final List<CapiShip>? ships,
    final CapiCarrier? carrier,
    final bool noCarrier = false,
    final List<CapiGoal>? goals,
    final DateTime? updated,
    final String? squadron,
    final bool noSquadron = false,
  }) => CapiState(
    status: status ?? this.status,
    commander: commander ?? this.commander,
    credits: credits ?? this.credits,
    ships: ships ?? this.ships,
    carrier: noCarrier ? null : carrier ?? this.carrier,
    noCarrier: noCarrier || (carrier == null && this.noCarrier),
    goals: goals ?? this.goals,
    updated: updated ?? this.updated,
    squadron: noSquadron ? null : squadron ?? this.squadron,
    noSquadron: noSquadron || (squadron == null && this.noSquadron),
  );

  Map<String, Object?> toJson() => {
    'status': status.name,
    'commander': ?commander,
    'credits': ?credits,
    if (ships.isNotEmpty) 'ships': [for (final s in ships) s.toJson()],
    'carrier': ?carrier?.toJson(),
    if (noCarrier) 'noCarrier': true,
    if (goals.isNotEmpty) 'goals': [for (final g in goals) g.toJson()],
    'updated': ?updated?.toUtc().toIso8601String(),
    'squadron': ?squadron,
    if (noSquadron) 'noSquadron': true,
  };

  static CapiState? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    return CapiState(
      status:
          CapiStatus.values.asNameMap()[json['status']] ??
          CapiStatus.notLoggedIn,
      commander: _str(json['commander']),
      credits: json['credits'] is int ? json['credits'] as int : null,
      ships: [
        if (json['ships'] is List)
          for (final s in json['ships'] as List) ?CapiShip.tryFromJson(s),
      ],
      carrier: CapiCarrier.tryFromJson(json['carrier']),
      noCarrier: json['noCarrier'] == true,
      goals: [
        if (json['goals'] is List)
          for (final g in json['goals'] as List) ?CapiGoal.tryFromJson(g),
      ],
      updated: DateTime.tryParse('${json['updated']}'),
      squadron: _str(json['squadron']),
      noSquadron: json['noSquadron'] == true,
    );
  }
}

/// The fleet in an answer of CAPI `/profile`: `ships` is a map by id - or,
/// for some accounts, a list. The current ship first, then by value.
List<CapiShip> fleetFromProfile(final Map<String, Object?> profile) {
  final commander = profile['commander'];
  final currentId = commander is Map ? _int(commander['currentShipId']) : null;
  final raw = profile['ships'];
  final entries = raw is Map ? raw.values : (raw is List ? raw : const []);
  final ships = [
    for (final s in entries) ?CapiShip.fromCapi(s, currentId: currentId),
  ];
  ships.sort((a, b) {
    if (a.current != b.current) return a.current ? -1 : 1;
    return (b.value ?? 0).compareTo(a.value ?? 0);
  });
  return ships;
}

/// The items of an answer of CAPI `/market`, shaped like those of
/// `Market.json`, so that the cargo page takes them as the market the player
/// has open.
List<Map<String, dynamic>> marketItemsFromCapi(
  final Map<String, Object?> json,
) {
  final commodities = json['commodities'];
  if (commodities is! List) return const [];
  return [
    for (final c in commodities)
      if (c is Map && _str(c['name']) != null)
        <String, dynamic>{
          'Name': '\$${_str(c['name'])!.toLowerCase()}_name;',
          'Name_Localised': ?_str(c['locName']),
          'SellPrice': ?_int(c['sellPrice']),
          'BuyPrice': ?_int(c['buyPrice']),
          'Demand': ?_int(c['demand']),
          'Stock': ?_int(c['stock']),
        },
  ];
}

/// The modules and ships of an answer of CAPI `/shipyard`: the station the
/// player last docked at. Module and ship names in lower case, as the
/// journal writes them. Not the `mercgear` modules: what Frontier means by
/// them is not documented, and they repeat modules of the other categories.
({
  int? id,
  String? station,
  List<OutfittingItem> modules,
  List<ShipyardItem> ships,
})
shipyardFromCapi(final Object? json) {
  if (json is! Map) {
    return (id: null, station: null, modules: const [], ships: const []);
  }
  final modules = json['modules'];
  final ships = json['ships'];
  final forSale = ships is Map ? ships['shipyard_list'] : null;
  final unavailable = ships is Map ? ships['unavailable_list'] : null;
  ShipyardItem? ship(final Object? s, {final bool listed = true}) {
    if (s is! Map) return null;
    final name = _str(s['name']);
    final price = _int(s['basevalue']);
    if (name == null || price == null) return null;
    return ShipyardItem(
      ship: name.toLowerCase(),
      price: price,
      unavailable: listed ? null : _str(s['unavailableReason']) ?? '',
    );
  }

  return (
    id: _int(json['id']),
    station: _str(json['name']),
    modules: [
      for (final m in modules is Map ? modules.values : const [])
        if (m is Map &&
            m['category'] != 'mercgear' &&
            _str(m['name']) != null &&
            _int(m['cost']) != null)
          OutfittingItem(
            item: _str(m['name'])!.toLowerCase(),
            price: _int(m['cost'])!,
          ),
    ],
    ships: [
      for (final s in forSale is Map ? forSale.values : const []) ?ship(s),
      for (final s in unavailable is List ? unavailable : const [])
        ?ship(s, listed: false),
    ],
  );
}

/// `Krait_MkII` as `Krait Mk II`, `Type9` as `Type-9 Heavy`: the name of a
/// ship type for players.
String shipTypeName(final String type) {
  final known = _shipNames[type.toLowerCase()];
  if (known != null) return known;
  return type
      .replaceAll('_', ' ')
      .replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ')
      .trim();
}

/// The names of all ship types, for players.
Iterable<String> get shipTypeNames => _shipNames.values.toSet();

/// The names of the ship types, by journal symbol (lower case). Checked
/// against EDCD's FDevIDs `shipyard.csv` (https://github.com/EDCD/FDevIDs) on
/// 2026-12-12: all 50 ships; written `Mk III` as the game shows it.
const Map<String, String> _shipNames = {
  'adder': 'Adder',
  'anaconda': 'Anaconda',
  'anacondamkii': 'Anaconda Mk II',
  'asp': 'Asp Explorer',
  'asp_scout': 'Asp Scout',
  'belugaliner': 'Beluga Liner',
  'cobramkiii': 'Cobra Mk III',
  'cobramkiv': 'Cobra Mk IV',
  'cobramkv': 'Cobra Mk V',
  'corsair': 'Corsair',
  'cutter': 'Imperial Cutter',
  'diamondback': 'Diamondback Scout',
  'diamondbackxl': 'Diamondback Explorer',
  'dolphin': 'Dolphin',
  'eagle': 'Eagle',
  'empire_courier': 'Imperial Courier',
  'empire_eagle': 'Imperial Eagle',
  'empire_trader': 'Imperial Clipper',
  'explorer_nx': 'Caspian Explorer',
  'federation_corvette': 'Federal Corvette',
  'federation_dropship': 'Federal Dropship',
  'federation_dropship_mkii': 'Federal Assault Ship',
  'federation_gunship': 'Federal Gunship',
  'ferdelance': 'Fer-de-Lance',
  'hauler': 'Hauler',
  'independant_trader': 'Keelback',
  'krait_light': 'Krait Phantom',
  'krait_mkii': 'Krait Mk II',
  'lakonminer': 'Type-11 Prospector',
  'mamba': 'Mamba',
  'mediumtransport01': 'Lynx Highliner',
  'mandalay': 'Mandalay',
  'mediumsmuggler01': 'Copperhead',
  'orca': 'Orca',
  'panthermkii': 'Panther Clipper Mk II',
  'python': 'Python',
  'python_nx': 'Python Mk II',
  'sidewinder': 'Sidewinder',
  'smallcombat01_nx': 'Kestrel Mk II',
  'type6': 'Type-6 Transporter',
  'type7': 'Type-7 Transporter',
  'type8': 'Type-8 Transporter',
  'type9': 'Type-9 Heavy',
  'type9_military': 'Type-10 Defender',
  'typex': 'Alliance Chieftain',
  'typex_2': 'Alliance Crusader',
  'typex_3': 'Alliance Challenger',
  'viper': 'Viper Mk III',
  'viper_mkiv': 'Viper Mk IV',
  'vulture': 'Vulture',
};

String? _str(final Object? v) => v is String && v.isNotEmpty ? v : null;

/// CAPI sends numbers as numbers - or as strings.
int? _int(final Object? v) => switch (v) {
  final num n => n.toInt(),
  final String s => num.tryParse(s)?.toInt(),
  _ => null,
};

DateTime? _time(final Object? v) {
  if (v is! String) return null;
  return DateTime.tryParse(v) ??
      DateTime.tryParse('${v.replaceFirst(' ', 'T')}Z');
}

int? _tierOf(final Object? v) {
  if (v is num) return v.toInt();
  if (v is! String) return null;
  return int.tryParse(RegExp(r'\d+').firstMatch(v)?.group(0) ?? '');
}
