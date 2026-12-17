import 'package:edna/mining/edtools_res.dart' show ResKind;
import 'package:edna/mining/res_sightings.dart' show ResSighting;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, DatabaseExecutor;

/// The Resource Extraction Sites the journal told of ([ResSighting]), in the
/// `res` table of `galaxy.db`: one row per system, kind and ring (`''` while
/// only the signal is known), with when it was seen last. The name and place
/// of the system come from its `system` row, which the journal import
/// fills; like `body`, a row may come before its system - the game writes
/// the signals of a system before the jump into it.
abstract final class ResStore {
  static Future<void> create(final Database db) => db.execute('''
    CREATE TABLE IF NOT EXISTS res (
      system_address INTEGER NOT NULL,
      kind TEXT NOT NULL,
      ring TEXT NOT NULL,
      seen INTEGER NOT NULL,
      PRIMARY KEY (system_address, kind, ring)
    ) WITHOUT ROWID
  ''');

  static double? _double(final Object? v) => v is num ? v.toDouble() : null;

  /// Every sighting, with its system where the galaxy knows it; [name]
  /// names systems whose row has no name (procedural ones).
  static Future<List<ResSighting>> read(
    final DatabaseExecutor db,
    final String? Function(int address, String? name) name,
  ) async => [
    for (final r in await db.rawQuery(
      'SELECT r.system_address, r.kind, r.ring, r.seen, s.name, s.x, s.y, s.z '
      'FROM res r LEFT JOIN system s ON s.address = r.system_address',
    ))
      if (ResKind.values.asNameMap()[r['kind']] case final kind?)
        ResSighting(
          address: r['system_address']! as int,
          kind: kind,
          ring: (r['ring']! as String).isEmpty ? null : r['ring'] as String,
          name: r['x'] == null
              ? null
              : name(r['system_address']! as int, r['name'] as String?),
          x: _double(r['x']),
          y: _double(r['y']),
          z: _double(r['z']),
          seen: DateTime.fromMillisecondsSinceEpoch(
            r['seen']! as int,
            isUtc: true,
          ),
        ),
  ];

  /// Keeps [sightings] through [execute], in the transaction of the journal
  /// file they came from; one seen before only gets later. Reading the same
  /// journal again adds nothing.
  static void write(
    final void Function(String sql, List<Object?> args) execute,
    final Iterable<ResSighting> sightings,
  ) {
    for (final s in sightings) {
      execute(
        'INSERT INTO res (system_address, kind, ring, seen) VALUES (?, ?, ?, ?) '
        'ON CONFLICT (system_address, kind, ring) DO UPDATE SET '
        'seen = max(excluded.seen, seen)',
        [s.address, s.kind.name, s.ring ?? '', s.seen.millisecondsSinceEpoch],
      );
    }
  }
}
