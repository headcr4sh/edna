import 'dart:io';

import 'package:edna/debug/log_db_io.dart';
import 'package:edna/debug/log_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('edna_logs_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<SqliteLogBackend> open({
    int maxBytes = 2 * 1000 * 1000,
    int softBytes = 1000 * 1000,
    int perStream = 1000000,
  }) async => (await SqliteLogBackend.open(
    File('${dir.path}/logs.sqlite'),
    factory: databaseFactoryFfi,
    maxBytes: maxBytes,
    softBytes: softBytes,
    perStream: perStream,
  ))!;

  LogEntry entry(LogStream s, int i, {DateTime? at, int size = 4000}) =>
      LogEntry(
        stream: s,
        level: LogLevel.info,
        message: 'entry $i',
        detail: 'x' * size,
        at: at,
      );

  test('the file never grows beyond its limit', () async {
    final db = await open();
    for (var round = 0; round < 40; round++) {
      await db.insert([
        for (var i = 0; i < 50; i++) entry(LogStream.inara, round * 50 + i),
      ]);
      expect(await db.fileBytes(), lessThanOrEqualTo(2 * 1000 * 1000));
      expect(
        File('${dir.path}/logs.sqlite').lengthSync(),
        lessThanOrEqualTo(2 * 1000 * 1000),
      );
    }
    // The newest are kept, the oldest went.
    final newest = await db.query(LogStream.inara, limit: 1);
    expect(newest.single.message, 'entry 1999');
    expect(await db.count(), lessThan(2000));
    await db.close();
  });

  test(
    'a burst larger than the limit is dropped rather than break it',
    () async {
      final db = await open();
      await db.insert([
        for (var i = 0; i < 40; i++) entry(LogStream.edsm, i, size: 60000),
      ]);
      expect(await db.fileBytes(), lessThanOrEqualTo(2 * 1000 * 1000));
      await db.close();
    },
  );

  test('once too large, streams are capped and old entries removed', () async {
    final db = await open(perStream: 50);
    final old = DateTime.now().subtract(const Duration(days: 2));
    await db.insert([
      for (var i = 0; i < 20; i++) entry(LogStream.galnet, i, at: old),
    ]);
    // Small: nothing is removed yet.
    expect(await db.count(LogStream.galnet), 20);
    for (var round = 0; round < 10; round++) {
      await db.insert([
        for (var i = 0; i < 40; i++) entry(LogStream.app, round * 40 + i),
      ]);
    }
    expect(await db.count(LogStream.galnet), 0);
    // Cut to 50 when it was too large; filled up again since.
    expect(await db.count(LogStream.app), lessThan(400));
    await db.close();
  });

  test('the search finds entries by message and detail', () async {
    final db = await open();
    await db.insert([
      LogEntry(stream: LogStream.app, level: LogLevel.info, message: 'Alpha'),
      LogEntry(
        stream: LogStream.app,
        level: LogLevel.warning,
        message: 'Beta',
        detail: '100% sure_thing',
      ),
      LogEntry(stream: LogStream.edsm, level: LogLevel.info, message: 'alpha'),
    ]);
    expect(
      (await db.query(LogStream.app, search: 'ALPHA')).single.message,
      'Alpha',
    );
    expect(
      (await db.query(LogStream.app, search: '0% s')).single.message,
      'Beta',
    );
    expect(await db.query(LogStream.app, search: '_x'), isEmpty);
    await db.close();
  });

  test('a file grown under other limits is cut down when opened', () async {
    var db = await open(maxBytes: 4 * 1000 * 1000, softBytes: 3900 * 1000);
    for (var round = 0; round < 30; round++) {
      await db.insert([
        for (var i = 0; i < 30; i++) entry(LogStream.app, round * 30 + i),
      ]);
    }
    expect(await db.fileBytes(), greaterThan(2 * 1000 * 1000));
    await db.close();
    db = await open();
    expect(await db.fileBytes(), lessThanOrEqualTo(2 * 1000 * 1000));
    await db.close();
  });

  test(
    'a smaller limit cuts the file down at once, a larger one lets it grow',
    () async {
      final db = (await SqliteLogBackend.open(
        File('${dir.path}/logs.sqlite'),
        factory: databaseFactoryFfi,
        maxBytes: 4 * 1000 * 1000,
      ))!;
      for (var round = 0; round < 30; round++) {
        await db.insert([
          for (var i = 0; i < 30; i++) entry(LogStream.app, round * 30 + i),
        ]);
      }
      expect(await db.fileBytes(), greaterThan(2 * 1000 * 1000));

      await db.limitTo(2 * 1000 * 1000);
      expect(db.softBytes, 1600 * 1000);
      expect(await db.fileBytes(), lessThanOrEqualTo(2 * 1000 * 1000));
      // The newest are kept.
      expect(
        (await db.query(LogStream.app, limit: 1)).single.message,
        'entry 899',
      );

      await db.limitTo(6 * 1000 * 1000);
      for (var round = 0; round < 30; round++) {
        await db.insert([
          for (var i = 0; i < 30; i++) entry(LogStream.app, round * 30 + i),
        ]);
      }
      // Beyond the old limit now.
      expect(await db.fileBytes(), greaterThan(2 * 1000 * 1000));
      expect(await db.fileBytes(), lessThanOrEqualTo(6 * 1000 * 1000));
      await db.close();
    },
  );

  test(
    'times are kept to the microsecond and ordered by, either way',
    () async {
      final db = await open();
      final t0 = DateTime.utc(2026, 12, 9, 10, 0, 0, 123, 456);
      // Logged out of order: the time decides, not the order of logging.
      await db.insert([
        LogEntry(
          stream: LogStream.app,
          level: LogLevel.info,
          message: 'second',
          at: t0.add(const Duration(microseconds: 1)),
        ),
        LogEntry(
          stream: LogStream.app,
          level: LogLevel.info,
          message: 'first',
          at: t0,
        ),
        LogEntry(
          stream: LogStream.app,
          level: LogLevel.info,
          message: 'third',
          at: t0.add(const Duration(seconds: 1)),
        ),
      ]);
      final newest = await db.query(LogStream.app);
      expect(newest.map((e) => e.message), ['third', 'second', 'first']);
      expect(newest.last.at.isAtSameMomentAs(t0), isTrue);
      expect(newest.last.at.microsecond, 456);
      final oldest = await db.query(LogStream.app, ascending: true);
      expect(oldest.map((e) => e.message), ['first', 'second', 'third']);
      // The limit keeps the newest, in either order.
      final two = await db.query(LogStream.app, limit: 2, ascending: true);
      expect(two.map((e) => e.message), ['second', 'third']);
      await db.close();
    },
  );

  test('a log of version 1 (milliseconds) is converted', () async {
    final path = '${dir.path}/logs.sqlite';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE log_entry (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'stream TEXT NOT NULL, at INTEGER NOT NULL, level TEXT NOT NULL, '
            'message TEXT NOT NULL, detail TEXT)',
          );
          await db.execute(
            'CREATE INDEX log_entry_stream ON log_entry (stream, id)',
          );
        },
      ),
    );
    final at = DateTime.now().subtract(const Duration(minutes: 5));
    await old.insert('log_entry', {
      'stream': 'app',
      'at': at.millisecondsSinceEpoch,
      'level': 'info',
      'message': 'old',
    });
    await old.close();
    final db = await open();
    final read = (await db.query(LogStream.app)).single;
    expect(read.at.millisecondsSinceEpoch, at.millisecondsSinceEpoch);
    await db.close();
  });
}
