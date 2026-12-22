import 'dart:io';

import 'package:edna/debug/sql/sql_access_io.dart';
import 'package:edna/debug/sql/sql_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

/// Runs until it is stopped.
const endless =
    'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n) '
    'SELECT count(*) FROM n';

void main() {
  late Directory dir;
  late SqlFiles files;
  late SqlConnection db;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('edna_sql');
    sqlite3.open('${dir.path}/ships.db')
      ..execute('CREATE TABLE ship (id INTEGER, name TEXT, data BLOB)')
      ..execute(
        'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n '
        "WHERE i < 250) INSERT INTO ship SELECT i, 'Ship ' || i, NULL FROM n",
      )
      ..execute("INSERT INTO ship VALUES (251, '100% o''Neill', x'0aff')")
      ..close();
    File('${dir.path}/notes.db').writeAsStringSync('no database at all');
    files = SqlFiles(() => dir);
    db = await files.open((await files.databases()).single);
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<SqlIssue> issue(final String sql) async => (await db.check(sql))!;

  test('databases, tables and pages', () async {
    expect((await files.databases()).single.name, 'ships.db');
    final ship = (await db.tables()).single;
    expect(ship.name, 'ship');
    expect(ship.columns.map((c) => '${c.name} ${c.type}'), [
      'id INTEGER',
      'name TEXT',
      'data BLOB',
    ]);
    final sql = browseSql(ship);
    final first = await db.run(sql);
    expect(first.columns, ['id', 'name', 'data']);
    expect(first.rows, hasLength(100));
    expect(first.hasMore, isTrue);
    final last = await db.run(sql, offset: 200);
    expect(last.rows, hasLength(51));
    expect(last.rows.first.first, 201);
    expect(last.hasMore, isFalse);
    expect(
      last.rows.last[2],
      isA<SqlCut>().having((c) => c.text, 'hex', '0aff'),
    );
  });

  test('filters', () async {
    final ship = (await db.tables()).single;
    final [id, name, data] = ship.columns;
    Future<List<Object?>> ids(final List<SqlFilter> filters) async => [
      for (final row in (await db.run(
        browseSql(ship, filters: filters, orderBy: 'id', descending: true),
      )).rows)
        row.first,
    ];
    expect(await ids([SqlFilter(id, SqlOperator.less, '3')]), [2, 1]);
    // Neither wildcards nor quotes are anything but text.
    expect(await ids([SqlFilter(name, SqlOperator.contains, "0% o'")]), [251]);
    expect(
      await ids([
        SqlFilter(name, SqlOperator.contains, 'ship 24'),
        SqlFilter(id, SqlOperator.greater, '247'),
      ]),
      [249, 248],
    );
    expect(await ids([SqlFilter(data, SqlOperator.notNull)]), [251]);
    expect(await ids([SqlFilter(name, SqlOperator.equals, 'Ship 7')]), [7]);
  });

  test('nothing but a single SELECT is run', () async {
    for (final sql in [
      'DELETE FROM ship',
      "INSERT INTO ship VALUES (1, '', NULL)",
      'DROP TABLE ship',
      "ATTACH '${dir.path}/new.db' AS n",
      "VACUUM INTO '${dir.path}/new.db'",
      'PRAGMA query_only = OFF',
      '/* SELECT */ UPDATE ship SET id = 1',
      'WITH x AS (SELECT 1) DELETE FROM ship',
      '',
    ]) {
      expect((await issue(sql)).kind, SqlIssueKind.notSelect, reason: sql);
      await expectLater(db.run(sql), throwsA(isA<SqlIssue>()), reason: sql);
    }
    expect(
      (await issue('SELECT 1; DELETE FROM ship')).kind,
      SqlIssueKind.several,
    );
    expect(await db.check("SELECT ';' ; -- the end"), isNull);
    final count = await db.run('SELECT count(*) FROM ship');
    expect(count.rows.single.single, 251);
    expect(File('${dir.path}/new.db').existsSync(), isFalse);
  });

  test('mistakes are found and located', () async {
    for (final (sql, wrong) in [
      ('SELECT nme FROM ship', 'nme'),
      ("SELECT 'ä', s.nope FROM ship s", 's.nope'),
      ('SELECT * FROM shp', 'shp'),
      ('SELECT * FROM "shp"', '"shp"'),
      ('SELECT id,, name FROM ship', ','),
      ('SELECT id FROM ship WHERE', 'WHERE'),
      ('SELECT foo(id) FROM ship', 'foo'),
      ('SELECT id FROM ship)', ')'),
      ('SELECT id # 1 FROM ship', '#'),
      ("SELECT 'open FROM ship", "'open FROM ship"),
    ]) {
      final found = await issue(sql);
      expect(found.message, isNotEmpty, reason: sql);
      expect(found.start, isNotNull, reason: '$sql: ${found.message}');
      expect(
        sql.substring(found.start!, found.end),
        wrong,
        reason: '$sql: ${found.message}',
      );
    }
  });

  test('a query which runs and runs can be stopped, at any time', () async {
    for (final wait in [Duration.zero, const Duration(milliseconds: 200)]) {
      final watch = Stopwatch()..start();
      final running = expectLater(
        db.run(endless),
        throwsA(
          isA<SqlIssue>().having((e) => e.kind, 'kind', SqlIssueKind.cancelled),
        ),
      );
      await Future<void>.delayed(wait);
      db.cancel();
      await running;
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
      // The connection goes on.
      expect((await db.run('SELECT 1')).rows.single, [1]);
    }
    // Closing stops it too.
    final running = expectLater(db.run(endless), throwsA(isA<SqlIssue>()));
    await db.close();
    await running;
  });

  test('a file which is no database cannot be opened', () async {
    final other = SqlDatabaseFile(
      name: 'none.db',
      path: '${dir.path}/none.db',
      bytes: 0,
    );
    await expectLater(files.open(other), throwsA(isA<SqlIssue>()));
  });
}
