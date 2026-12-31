import 'package:edna/earnings/earnings_tracker.dart' show EarningKind;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// The game sessions of each commander and their payments, in `galaxy.db`.
/// They are written with the state of the commander, see `SessionLog`, and
/// stay when the journals they come from are gone.
abstract final class SessionHistoryStore {
  /// How many sessions [read] tells at once.
  static const pageSize = 20;

  /// Those which refer to others first.
  static const tables = [
    'credit_transaction_item',
    'credit_transaction',
    'game_session',
  ];

  static Future<void> create(final DatabaseExecutor db) async {
    for (final sql in const [
      'CREATE TABLE IF NOT EXISTS game_session ('
          'commander_id INTEGER NOT NULL REFERENCES commander(id), '
          'started_at INTEGER NOT NULL, ended_at INTEGER NOT NULL, mode TEXT, '
          'private_group TEXT, credits INTEGER, '
          'PRIMARY KEY (commander_id, started_at)) WITHOUT ROWID',
      'CREATE TABLE IF NOT EXISTS credit_transaction ('
          'commander_id INTEGER NOT NULL REFERENCES commander(id), '
          'session INTEGER NOT NULL, number INTEGER NOT NULL, '
          'at INTEGER NOT NULL, event TEXT, kind TEXT NOT NULL, '
          'amount INTEGER NOT NULL, note TEXT, '
          'PRIMARY KEY (commander_id, session, number)) WITHOUT ROWID',
      'CREATE TABLE IF NOT EXISTS credit_transaction_item ('
          'commander_id INTEGER NOT NULL REFERENCES commander(id), '
          'session INTEGER NOT NULL, number INTEGER NOT NULL, '
          'position INTEGER NOT NULL, symbol TEXT NOT NULL, '
          'name TEXT NOT NULL, count INTEGER NOT NULL, '
          'PRIMARY KEY (commander_id, session, number, position)) '
          'WITHOUT ROWID',
    ]) {
      await db.execute(sql);
    }
  }

  static String _at(final Object? ms) => DateTime.fromMillisecondsSinceEpoch(
    ms! as int,
    isUtc: true,
  ).toIso8601String();

  /// The sessions of the commander [fid] which began before `before`, newest
  /// first, and whether there are `more` - or the payments of the one which began at `session`. Each session
  /// is the JSON of an `EarningsState`.
  static Future<Object?> read(
    final DatabaseExecutor db,
    final String fid,
    final Map<String, Object?> params,
  ) async {
    final commander = (await db.query(
      'commander',
      columns: ['id'],
      where: 'fid = ?',
      whereArgs: [fid],
    )).firstOrNull?['id'];
    if (commander == null) return null;
    if (params['session'] case final int session) {
      return _payments(db, commander, session);
    }
    final before = params['before'];
    final found = await db.query(
      'game_session',
      where: 'commander_id = ?${before is int ? ' AND started_at < ?' : ''}',
      whereArgs: [commander, if (before is int) before],
      orderBy: 'started_at DESC',
      limit: pageSize + 1,
    );
    if (found.isEmpty) return const {'sessions': <Object?>[]};
    final sessions = found.take(pageSize).toList();
    final totals = <Object?, Map<String, Object?>>{};
    for (final row in await db.rawQuery(
      'SELECT session, kind, SUM(amount) AS amount FROM credit_transaction '
      'WHERE commander_id = ? AND session BETWEEN ? AND ? AND kind != ? '
      'GROUP BY session, kind ORDER BY session, kind',
      [
        commander,
        sessions.last['started_at'],
        sessions.first['started_at'],
        EarningKind.assets.name,
      ],
    )) {
      (totals[row['session']] ??= {})[row['kind']! as String] = row['amount'];
    }
    return {
      'more': found.length > pageSize,
      'sessions': [
        for (final row in sessions)
          {
            'started': _at(row['started_at']),
            'last': _at(row['ended_at']),
            'mode': ?row['mode'],
            'group': ?row['private_group'],
            'credits': ?row['credits'],
            'totals': totals[row['started_at']] ?? const <String, Object?>{},
          },
      ],
    };
  }

  static Future<Object?> _payments(
    final DatabaseExecutor db,
    final Object commander,
    final int session,
  ) async {
    const where = 'commander_id = ? AND session = ?';
    final items = <Object?, List<Object?>>{};
    for (final row in await db.query(
      'credit_transaction_item',
      where: where,
      whereArgs: [commander, session],
      orderBy: 'number, position',
    )) {
      (items[row['number']] ??= []).add({
        'symbol': row['symbol'],
        'name': row['name'],
        'count': row['count'],
      });
    }
    return {
      'recent': [
        for (final row in await db.query(
          'credit_transaction',
          where: where,
          whereArgs: [commander, session],
          orderBy: 'number DESC',
        ))
          {
            'at': _at(row['at']),
            'kind': row['kind'],
            'amount': row['amount'],
            'note': ?row['note'],
            'commodities': ?items[row['number']],
            if (row['event'] == 'ColonisationContribution')
              'constructionDelivery': true,
          },
      ],
    };
  }
}
