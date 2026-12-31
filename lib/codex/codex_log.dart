import 'dart:convert' show LineSplitter, jsonDecode;
import 'dart:io' show Directory, File;

import 'package:edna/data/kept_state.dart';
import 'package:edna/player_journal/journal_log_file.dart';
import 'package:flutter/foundation.dart' show compute;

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

/// A sale of organic data: when, the value and the bonus.
typedef _Sale = ({DateTime at, int value, int bonus});

/// The codex log of every commander who played on this machine.
final class _Commander {
  final Map<int, _Logged> logged = {};

  /// By the variant symbol, lower case.
  final Map<String, _Sale> sold = {};

  Map<String, Object?> toJson() => {
    'logged': {for (final e in logged.entries) '${e.key}': e.value.toJson()},
    'sold': {
      for (final e in sold.entries)
        e.key: {
          'at': e.value.at.toIso8601String(),
          'value': e.value.value,
          'bonus': e.value.bonus,
        },
    },
  };

  static _Commander fromJson(final Object? j) {
    final c = _Commander();
    if (j is! Map) return c;
    if (j['logged'] case final Map<Object?, Object?> logged) {
      for (final e in logged.entries) {
        final id = int.tryParse('${e.key}');
        final l = _Logged.tryFromJson(e.value);
        if (id != null && l != null) c.logged[id] = l;
      }
    }
    if (j['sold'] case final Map<Object?, Object?> sold) {
      for (final e in sold.entries) {
        final v = e.value;
        final at = v is Map ? DateTime.tryParse('${v['at']}') : null;
        if (v is! Map || at == null) continue;
        c.sold['${e.key}'] = (
          at: at.toUtc(),
          value: (v['value'] as num?)?.toInt() ?? 0,
          bonus: (v['bonus'] as num?)?.toInt() ?? 0,
        );
      }
    }
    return c;
  }
}

/// The codex log of the commander playing, from `CodexEntry` and
/// `SellOrganicData` events.
///
/// The journal of a session only holds what was logged in it, so the log is
/// [kept] (see [load]) and the older journal files are read once
/// (see [readJournals]). Applying an event twice changes nothing, so reading
/// a journal again is harmless.
class CodexTracker {
  CodexTracker({this.kept});

  /// Where the logs are kept: one for each commander, and as `read` how far
  /// the journals are; `null` keeps them in memory only.
  KeptState? kept;

  final Map<String, _Commander> _commanders = {};

  /// The commander of the journal read live.
  String? _commander;

  /// The newest journal file [readJournals] has read.
  String? _read;

  /// Events which came while [load] was reading.
  List<Map<String, dynamic>>? _held;

  void clear() {
    _commanders.clear();
    _commander = null;
    _read = null;
  }

  /// The log of the commander playing.
  CodexLog get log {
    final c = _commanders[_commander];
    if (c == null) return const CodexLog();
    return CodexLog({
      for (final MapEntry(key: id, value: l) in c.logged.entries)
        id: CodexFind(
          id: id,
          first: DateTime.utc(l.first.year, l.first.month, l.first.day),
          system: l.system,
          regions: l.regions.toList()..sort(),
          name: l.name.isEmpty ? null : l.name,
          paid: switch (c.sold[l.symbol.toLowerCase()]) {
            final s? => s.value + s.bonus,
            null => null,
          },
          systemAddress: l.address,
          bodyId: l.bodyId,
          latitude: l.latitude,
          longitude: l.longitude,
        ),
    });
  }

  /// Takes the journal event [json] into account; returns whether the log of
  /// the commander playing changed.
  bool apply(final Map<String, dynamic> json) {
    if (_held case final held?) {
      held.add(json);
      return false;
    }
    switch (json['event']) {
      case 'Commander' || 'LoadGame':
        final name = json['Name'] ?? json['Commander'];
        if (name is! String || name.isEmpty || name == _commander) {
          return false;
        }
        _commander = name;
        return true;
    }
    final changed = _record(_commander, json);
    if (changed) _save(_commander!);
    return changed;
  }

  /// Puts [json] into the log of [commander]; returns whether it changed.
  bool _record(final String? commander, final Map<String, dynamic> json) {
    final event = json['event'];
    if (commander == null ||
        (event != 'CodexEntry' && event != 'SellOrganicData')) {
      return false;
    }
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return false;
    String text(final String key) =>
        (json['${key}_Localised'] ?? json[key] ?? '').toString().trim();
    switch (json['event']) {
      case 'CodexEntry':
        final id = (json['EntryID'] as num?)?.toInt();
        if (id == null) return false;
        final c = _commanders.putIfAbsent(commander, _Commander.new);
        final region = text('Region');
        final known = c.logged[id];
        if (known == null) {
          c.logged[id] =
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
          // Logged before places were kept: read again, see [load].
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
        final c = _commanders.putIfAbsent(commander, _Commander.new);
        var changed = false;
        for (final b in bio) {
          if (b is! Map || b['Variant'] is! String) continue;
          final key = (b['Variant'] as String).toLowerCase();
          final last = c.sold[key];
          if (last != null && !at.isAfter(last.at)) continue;
          c.sold[key] = (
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

  /// Raised when the log keeps more: the journals are read again.
  static const _version = 2;

  void _save(final String commander) =>
      kept?.write('$_prefix$commander', _commanders[commander]!.toJson());

  static const _prefix = 'commander:';

  /// Reads the kept log; returns whether the log of the commander playing
  /// changed. The events [apply] got meanwhile are applied after it.
  Future<bool> load() async {
    final kept = this.kept;
    if (kept == null) return false;
    final held = _held = [];
    final before = log.toJson().toString();
    try {
      final json = await kept.read();
      // A log of before places were kept reads the journals again.
      if (json['read'] case {'version': _version, 'file': final String file}) {
        _read = file;
      }
      for (final MapEntry(:key, :value) in json.entries) {
        if (!key.startsWith(_prefix)) continue;
        final log = _Commander.fromJson(value);
        final now = _commanders.putIfAbsent(
          key.substring(_prefix.length),
          _Commander.new,
        );
        // What this run logged is applied again below.
        now.logged.addAll(log.logged);
        now.sold.addAll(log.sold);
      }
    } finally {
      _held = null;
    }
    for (final json in held) {
      apply(json);
    }
    return before != log.toJson().toString();
  }

  /// Reads the journal files in [directory] which are older than the newest
  /// - the one the game writes to, read live - and newer than the last read
  /// before; returns whether the log of the commander playing changed.
  Future<bool> readJournals(final Directory directory) async {
    final files = await journalLogFiles(playerJournalPath: directory);
    if (files.length < 2) return false;
    final read = _read == null
        ? null
        : JournalLogFileName.of(File('${directory.path}/$_read'));
    final paths = [
      for (final f in files.take(files.length - 1))
        if (read == null || f.isNewerThan(read)) f.file.path,
    ];
    if (paths.isEmpty) return false;
    final before = log.toJson().toString();
    final changed = {
      for (final (commander, json) in await compute(_scan, paths))
        if (_record(commander, json)) commander,
    };
    _read = files[files.length - 2].toString();
    // Together, so that nothing counts as read whose log is not kept.
    changed.forEach(_save);
    kept?.write('read', {'version': _version, 'file': _read});
    return before != log.toJson().toString();
  }
}

/// The events of the codex in the journal files at [paths], each with the
/// commander whose file it is. Runs in an isolate: the journals of years
/// are hundreds of megabytes.
List<(String, Map<String, dynamic>)> _scan(final List<String> paths) {
  final wanted = RegExp(
    r'"event"\s*:\s*"(CodexEntry|SellOrganicData|Commander|LoadGame)"',
  );
  final found = <(String, Map<String, dynamic>)>[];
  for (final path in paths) {
    String? commander;
    try {
      for (final line in const LineSplitter().convert(
        File(path).readAsStringSync(),
      )) {
        if (!wanted.hasMatch(line)) continue;
        final json = jsonDecode(line);
        if (json is! Map<String, dynamic>) continue;
        switch (json['event']) {
          case 'Commander' || 'LoadGame':
            final name = json['Name'] ?? json['Commander'];
            if (name is String && name.isNotEmpty) commander = name;
          default:
            if (commander != null) found.add((commander, json));
        }
      }
    } on Object {
      // A damaged or vanished file: what was read of it is kept.
    }
  }
  return found;
}
