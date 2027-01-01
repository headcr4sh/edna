import 'package:edna/player_state/state_table.dart';

/// An entry of the in-game codex the commander logged, see [CodexLog].
final class CodexFind {
  const CodexFind({
    required this.id,
    required this.first,
    this.system = '',
    this.regions = const [],
    this.name,
    this.paid,
    this.systemAddress,
    this.bodyId,
    this.latitude,
    this.longitude,
  });

  /// The `EntryID` of the journal.
  final int id;

  /// The day it was first logged, UTC.
  final DateTime first;

  /// The system it was first logged in.
  final String system;

  /// The regions of the galaxy it was logged in, as the game named them.
  final List<String> regions;

  /// The name in the language of the game, `null` where the English one of
  /// the codex reference is the same.
  final String? name;

  /// What Vista Genomics paid for it last time, bonus included.
  final int? paid;

  /// Where it was first logged, as far as the journal said: the system, the
  /// body and the position on it - to bookmark it.
  final String? systemAddress;
  final int? bodyId;
  final double? latitude;
  final double? longitude;

  static final _epoch = DateTime.utc(1970);

  /// Compact, as clients get it: a log may hold a thousand entries.
  List<Object?> toJson(final List<String> regionTable) => [
    id,
    first.difference(_epoch).inDays,
    system,
    [for (final r in regions) regionTable.indexOf(r)],
    name,
    paid,
    systemAddress,
    bodyId,
    latitude,
    longitude,
  ];

  static CodexFind? tryFromJson(
    final Object? j,
    final List<String> regionTable,
  ) {
    if (j is! List || j.length < 6 || j[0] is! int || j[1] is! int) {
      return null;
    }
    return CodexFind(
      id: j[0] as int,
      first: _epoch.add(Duration(days: j[1] as int)),
      system: j[2] is String ? j[2] as String : '',
      regions: [
        if (j[3] is List)
          for (final i in j[3] as List)
            if (i is int && i >= 0 && i < regionTable.length) regionTable[i],
      ],
      name: j[4] is String ? j[4] as String : null,
      paid: j[5] is int ? j[5] as int : null,
      systemAddress: j.length > 6 && j[6] is String ? j[6] as String : null,
      bodyId: j.length > 7 && j[7] is int ? j[7] as int : null,
      latitude: j.length > 8 && j[8] is num ? (j[8] as num).toDouble() : null,
      longitude: j.length > 9 && j[9] is num ? (j[9] as num).toDouble() : null,
    );
  }
}

/// What the commander logged in the codex of the game: every `CodexEntry` of
/// their journal, with what Vista Genomics paid (`SellOrganicData`).
final class CodexLog {
  const CodexLog([this.finds = const {}]);

  /// By entry ID.
  final Map<int, CodexFind> finds;

  bool get isEmpty => finds.isEmpty;

  Map<String, Object?> toJson() {
    final regions = {for (final f in finds.values) ...f.regions}.toList();
    return {
      'regions': regions,
      'finds': [for (final f in finds.values) f.toJson(regions)],
    };
  }

  static CodexLog tryFromJson(final Object? j) {
    if (j is! Map || j['finds'] is! List) return const CodexLog();
    final regions = [
      if (j['regions'] is List)
        for (final r in j['regions'] as List) '$r',
    ];
    final finds = <int, CodexFind>{};
    for (final f in j['finds'] as List) {
      final find = CodexFind.tryFromJson(f, regions);
      if (find != null) finds[find.id] = find;
    }
    return CodexLog(finds);
  }
}

/// One entry as the journal logged it, see [CodexTracker].
final class _Logged {
  _Logged(this.symbol, this.name, this.system, this.first, this.last);

  /// `$Codex_Ent_..._Name;`, how `SellOrganicData` names the variant.
  final String symbol;
  String name;
  String system;
  DateTime first;
  DateTime last;
  final Set<String> regions = {};

  /// Where it was first logged, see [CodexFind.systemAddress].
  String? address;
  int? bodyId;
  double? latitude;
  double? longitude;

  /// Takes where the event [json] logged it.
  void place(final Map<String, dynamic> json) {
    final a = json['SystemAddress'];
    address = a is num ? '${a.toInt()}' : null;
    bodyId = (json['BodyID'] as num?)?.toInt();
    latitude = (json['Latitude'] as num?)?.toDouble();
    longitude = (json['Longitude'] as num?)?.toDouble();
  }

  Map<String, Object?> toJson() => {
    'symbol': symbol,
    'name': name,
    'system': system,
    'first': first.toIso8601String(),
    'last': last.toIso8601String(),
    'regions': regions.toList(),
    'address': ?address,
    'bodyId': ?bodyId,
    'lat': ?latitude,
    'lon': ?longitude,
  };

  static _Logged? tryFromJson(final Object? j) {
    if (j is! Map) return null;
    final first = DateTime.tryParse('${j['first']}');
    final last = DateTime.tryParse('${j['last']}');
    if (first == null || last == null) return null;
    return _Logged(
        '${j['symbol'] ?? ''}',
        '${j['name'] ?? ''}',
        '${j['system'] ?? ''}',
        first.toUtc(),
        last.toUtc(),
      )
      ..regions.addAll([
        if (j['regions'] is List)
          for (final r in j['regions'] as List) '$r',
      ])
      ..address = j['address'] is String ? j['address'] as String : null
      ..bodyId = (j['bodyId'] as num?)?.toInt()
      ..latitude = (j['lat'] as num?)?.toDouble()
      ..longitude = (j['lon'] as num?)?.toDouble();
  }
}

/// What the player got for an organism, the last time they sold one.
typedef _Sale = ({DateTime at, int value, int bonus});

/// The codex log of a commander, from `CodexEntry` and `SellOrganicData`
/// events. Applying an event twice changes nothing.
class CodexTracker {
  static const tables = [
    StateTable(
      'commander_codex',
      {
        'symbol': 'symbol TEXT',
        'name': 'name TEXT',
        'system': 'system TEXT',
        'first': 'first_at TEXT',
        'last': 'last_at TEXT',
        'regions': 'regions TEXT_LIST',
        'address': 'system_address TEXT',
        'bodyId': 'body_id INTEGER',
        'lat': 'latitude REAL',
        'lon': 'longitude REAL',
      },
      at: 'logged',
      index: 'entry_id',
      keyed: true,
    ),
    StateTable(
      'commander_codex_sale',
      {
        '#': 'variant TEXT',
        'at': 'at TEXT',
        'value': 'value INTEGER',
        'bonus': 'bonus INTEGER',
      },
      at: 'sold',
      index: 'position',
    ),
  ];

  static const events = {'CodexEntry', 'SellOrganicData'};

  /// By codex entry id.
  final Map<int, _Logged> _logged = {};

  /// By the symbol of the variant, in lower case.
  final Map<String, _Sale> _sold = {};

  /// See [takeFinds].
  final List<(String, List<Object?>)> _finds = [];

  void clear() {
    _logged.clear();
    _sold.clear();
    _finds.clear();
  }

  /// A new career began at [career]: what was logged and sold before is not
  /// in its codex.
  void startOver(final DateTime career) {
    _logged.removeWhere((_, entry) => entry.last.isBefore(career));
    _sold.removeWhere((_, sale) => sale.at.isBefore(career));
  }

  /// The statements for the `CodexFindStore` since the last call, whose first
  /// value - the commander - is left out. Running one twice changes nothing.
  List<(String, List<Object?>)> takeFinds() {
    final finds = List.of(_finds);
    _finds.clear();
    return finds;
  }

  void _find(final int id, final DateTime at, final Map<String, dynamic> json) {
    final address = json['SystemAddress'];
    if (address is! int) return;
    final region = json['Region'];
    final body = json['BodyID'];
    final voucher = json['VoucherAmount'];
    _finds.add((
      'INSERT INTO codex_find (commander_id, entry_id, system_address, '
          'body_id, first_at, last_at, region, latitude, longitude, is_new, '
          'voucher) VALUES (?1, ?2, ?3, ?4, ?5, ?5, ?6, ?7, ?8, ?9, ?10) '
          'ON CONFLICT (commander_id, entry_id, system_address, '
          'ifnull(body_id, -1)) DO UPDATE SET '
          // The position is the one of the first time.
          'latitude = CASE WHEN excluded.first_at < first_at '
          'THEN excluded.latitude ELSE latitude END, '
          'longitude = CASE WHEN excluded.first_at < first_at '
          'THEN excluded.longitude ELSE longitude END, '
          'first_at = min(first_at, excluded.first_at), '
          'last_at = max(last_at, excluded.last_at), '
          'region = coalesce(region, excluded.region), '
          'is_new = max(is_new, excluded.is_new), '
          'voucher = coalesce(voucher, excluded.voucher)',
      [
        id,
        address,
        body is int ? body : null,
        at.millisecondsSinceEpoch,
        region is String ? region : null,
        (json['Latitude'] as num?)?.toDouble(),
        (json['Longitude'] as num?)?.toDouble(),
        json['IsNewEntry'] == true ? 1 : 0,
        voucher is int ? voucher : null,
      ],
    ));
  }

  Map<String, Object?> toJson() => {
    'logged': {for (final e in _logged.entries) '${e.key}': e.value.toJson()},
    'sold': {
      for (final e in _sold.entries)
        e.key: {
          'at': e.value.at.toIso8601String(),
          'value': e.value.value,
          'bonus': e.value.bonus,
        },
    },
  };

  void restore(final Object? json) {
    clear();
    merge(json);
  }

  /// Adds what [json], see [toJson], knows beyond this log.
  void merge(final Object? json) {
    if (json is! Map) return;
    if (json['logged'] case final Map<Object?, Object?> logged) {
      for (final e in logged.entries) {
        final id = int.tryParse('${e.key}');
        final other = _Logged.tryFromJson(e.value);
        if (id == null || other == null) continue;
        final known = _logged[id];
        if (known == null || other.first.isBefore(known.first)) {
          _logged[id] = other
            ..regions.addAll({...?known?.regions})
            ..last = known != null && known.last.isAfter(other.last)
                ? known.last
                : other.last;
        } else {
          known.regions.addAll(other.regions);
        }
      }
    }
    if (json['sold'] case final Map<Object?, Object?> sold) {
      for (final e in sold.entries) {
        final v = e.value;
        final at = v is Map ? DateTime.tryParse('${v['at']}')?.toUtc() : null;
        if (v is! Map || at == null) continue;
        if (_sold['${e.key}'] case final known? when !at.isAfter(known.at)) {
          continue;
        }
        _sold['${e.key}'] = (
          at: at,
          value: (v['value'] as num?)?.toInt() ?? 0,
          bonus: (v['bonus'] as num?)?.toInt() ?? 0,
        );
      }
    }
  }

  CodexLog get log => CodexLog({
    for (final MapEntry(key: id, value: l) in _logged.entries)
      id: CodexFind(
        id: id,
        first: DateTime.utc(l.first.year, l.first.month, l.first.day),
        system: l.system,
        regions: l.regions.toList()..sort(),
        name: l.name.isEmpty ? null : l.name,
        paid: switch (_sold[l.symbol.toLowerCase()]) {
          final s? => s.value + s.bonus,
          null => null,
        },
        systemAddress: l.address,
        bodyId: l.bodyId,
        latitude: l.latitude,
        longitude: l.longitude,
      ),
  });

  /// Takes the journal event [json] into account; returns whether the log
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return false;
    String text(final String key) =>
        (json['${key}_Localised'] ?? json[key] ?? '').toString().trim();
    switch (json['event']) {
      case 'CodexEntry':
        final id = (json['EntryID'] as num?)?.toInt();
        if (id == null) return false;
        _find(id, at, json);
        final region = text('Region');
        final known = _logged[id];
        if (known == null) {
          _logged[id] =
              _Logged(
                  '${json['Name'] ?? ''}',
                  text('Name'),
                  text('System'),
                  at,
                  at,
                )
                ..regions.addAll([if (region.isNotEmpty) region])
                ..place(json);
          return true;
        }
        final before = known.toJson().toString();
        if (at.isBefore(known.first)) {
          known
            ..first = at
            ..system = text('System')
            ..place(json);
        } else if (known.address == null && !at.isAfter(known.first)) {
          // Logged before places were kept: this is the same event again.
          known.place(json);
        }
        if (at.isAfter(known.last)) {
          known
            ..last = at
            ..name = text('Name');
        }
        if (region.isNotEmpty) known.regions.add(region);
        return before != known.toJson().toString();
      case 'SellOrganicData':
        final bio = json['BioData'];
        if (bio is! List) return false;
        var changed = false;
        for (final b in bio) {
          if (b is! Map || b['Variant'] is! String) continue;
          final key = (b['Variant'] as String).toLowerCase();
          final last = _sold[key];
          if (last != null && !at.isAfter(last.at)) continue;
          _sold[key] = (
            at: at,
            value: (b['Value'] as num?)?.toInt() ?? 0,
            bonus: (b['Bonus'] as num?)?.toInt() ?? 0,
          );
          changed = true;
        }
        return changed;
    }
    return false;
  }
}
