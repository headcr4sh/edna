import 'package:edna/galaxy_map/galaxy_cells.dart' show boxelCells;
import 'package:edna/galaxy_map/procedural_names.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

const _limit = 12;
const _fields = 'address, name, x, y, z, star_class';
const positionedSystems =
    'SELECT $_fields FROM system WHERE cell IS NOT NULL AND ';

int? _sector(final Database db, final String name) =>
    db.select('SELECT id FROM sector WHERE name = ?', [name]).firstOrNull?['id']
        as int?;

/// Both a literal and a procedural spelling can exist. Even an unpositioned
/// second record makes a name ambiguous for name-only reports.
List<List<Object?>> namedSystems(
  final Database db,
  final String name, {
  required final bool unique,
}) {
  final parsed = ProceduralPrefix.parse(name);
  final id = parsed == null ? null : _sector(db, parsed.sector);
  final address = id == null ? null : parsed!.address(id);
  final matches = db.select(
    'SELECT $_fields, cell FROM system WHERE name = ? '
    // A rename keeps its procedural alias. UNION also handles a stored
    // spelling that differs from the procedural one only by case.
    'UNION SELECT $_fields, cell FROM system WHERE address = ? '
    'ORDER BY address',
    [name, address],
  ).rows;
  if (unique && matches.length != 1) return const [];
  final first = matches.where((row) => row.last != null).firstOrNull;
  return first == null ? const [] : [first.sublist(0, 6)];
}

/// Prefix search is bounded by the stored name index and the cells of
/// matching sectors or boxels. No synthetic system is returned to the map.
List<List<Object?>> completeSystems(
  final Database db,
  final String text, {
  required final bool includeAliases,
}) {
  final prefix = text.trim();
  if (prefix.isEmpty || prefix.length > 200) return const [];
  // A high sentinel keeps 'z' in range under SQLite's NOCASE collation.
  final rows = db.select(
    '${positionedSystems}name >= ? AND name < ? ORDER BY name, address LIMIT $_limit',
    [prefix, '$prefix\u{10ffff}'],
  ).rows;
  final matches = {for (final row in rows) row.first as int: row};
  final lower = prefix.toLowerCase();
  final numeric = RegExp(r'^\d{1,19}$').hasMatch(prefix)
      ? int.tryParse(prefix)
      : null;
  if (numeric != null) {
    for (final row in db.select('${positionedSystems}address = ?', [
      numeric,
    ]).rows) {
      matches[numeric] = row;
    }
  } else {
    for (final row in _proceduralMatches(db, lower)) {
      final address = row.first as int;
      final stored = row[1] as String?;
      // Only explain hits the displayed name cannot explain on its own.
      // Older clients expect exactly six fields for every system.
      matches[address] =
          includeAliases &&
              stored != null &&
              !stored.toLowerCase().startsWith(lower)
          ? [...row, systemName(address, null)]
          : row;
    }
  }
  // Rank by the spelling that matched. Otherwise
  // a late-sorting rename can fall outside the completion limit even on an
  // exact address match.
  String key(final List<Object?> row) {
    final address = row.first as int;
    if (address == numeric) return '';
    final stored = (row[1] as String?)?.toLowerCase();
    if (stored == lower) return lower;
    final procedural = systemName(address, null).toLowerCase();
    if (procedural == lower) return lower;
    return stored != null && stored.startsWith(lower) ? stored : procedural;
  }

  final result = matches.values.toList()
    ..sort((a, b) {
      final byName = key(a).compareTo(key(b));
      return byName != 0 ? byName : (a.first as int).compareTo(b.first as int);
    });
  return result.take(_limit).toList();
}

// Before the mass code is known, the user may have entered a sector prefix
// or a full sector followed by part of the three letters.
final _partial = RegExp(r'^([a-z]+(?: [a-z]+)?) ([a-z](?:[a-z]-?)?)$');

Iterable<List<Object?>> _proceduralMatches(
  final Database db,
  final String prefix,
) sync* {
  final parsed = ProceduralPrefix.parse(prefix);
  final boxes = <({int base, String digits})>[];
  int? exact;
  if (parsed != null) {
    final sector = _sector(db, parsed.sector);
    if (sector == null) return;
    exact = parsed.address(sector);
    boxes.addAll(parsed.boxels(sector));
  } else {
    final partial = _partial.firstMatch(prefix);
    if (partial != null) {
      final id = _sector(db, partial[1]!);
      if (id != null) boxes.add(_sectorBox(id));
    }
    for (final row in db.select(
      'SELECT id FROM sector WHERE name >= ? AND name < ? ORDER BY name LIMIT $_limit',
      [prefix, '$prefix\u{10ffff}'],
    )) {
      boxes.add(_sectorBox(row['id'] as int));
    }
  }
  if (boxes.isEmpty) return;
  // The cell index contains the address (rowid). Only visit the actual table
  // for hits. In particular, never materialise a whole dense sector in Dart.
  final ids = db.prepare(
    'SELECT address FROM system WHERE cell BETWEEN ? AND ? AND (address & ?) = ?',
  );
  final lookup = db.prepare('${positionedSystems}address = ?');
  try {
    var count = 0;
    if (exact != null) {
      // An older EDSM coordinate can put a known address in the wrong cell.
      for (final row in lookup.select([exact]).rows) {
        yield row;
        count++;
      }
    }
    for (final (:base, :digits) in boxes) {
      final (first, last) = boxelCells(base);
      final shift = systemNumberShift(base & 7);
      final mask = parsed == null ? 0 : (1 << shift) - 1;
      final cursor = ids.selectCursor([first, last, mask, base & mask]);
      while (cursor.moveNext()) {
        final address = cursor.current['address'] as int;
        if (address == exact || address < 0 || address >= 1 << 55) continue;
        if (parsed == null) {
          if (!systemName(address, null).toLowerCase().startsWith(prefix)) {
            continue;
          }
        } else if (digits.isNotEmpty &&
            !(address >> shift).toString().startsWith(digits)) {
          continue;
        }
        for (final row in lookup.select([address]).rows) {
          yield row;
          if (++count == _limit) return;
        }
      }
    }
  } finally {
    ids.close();
    lookup.close();
  }
}

/// One mass-h boxel covers the whole sector.
({int base, String digits}) _sectorBox(final int id) => (
  base: ((id & 127) << 16) | (((id >> 7) & 63) << 10) | ((id >> 14) << 3) | 7,
  digits: '',
);
