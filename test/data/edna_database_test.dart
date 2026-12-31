import 'dart:io';

import 'package:edna/data/edna_database.dart';
import 'package:edna/data/edna_database_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show OpenDatabaseOptions;
import 'package:sqlite3/sqlite3.dart' show SqliteException;

void main() {
  test('nothing else in the app opens a database', () {
    const controller = {
      'lib/data/edna_database.dart',
      'lib/data/edna_database_native.dart',
    };
    // Also across lines, and by the factories which would open one.
    final opens = RegExp(
      r'\bdatabaseFactory\w*|\bopen(?:ReadOnly)?Database\s*\(|'
      r'\bsqlite3\s*\.\s*open\w*\s*\(',
    );
    expect([
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (file.path.replaceAll(r'\', '/') case final path
              when !controller.contains(path) &&
                  opens.hasMatch(file.readAsStringSync()))
            path,
    ], isEmpty);
  });

  group('a database', () {
    late Directory dir;
    late File file;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('edna_database');
      file = File('${dir.path}/below/test.db');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('has one connection which writes', () async {
      final db = await EdnaDatabase.open(file, OpenDatabaseOptions());
      expect(
        identical(db, await EdnaDatabase.open(file, OpenDatabaseOptions())),
        isTrue,
      );
      await db.close();
    });

    test('is read as it was when the snapshot began', () async {
      final db = await EdnaDatabase.open(file, OpenDatabaseOptions());
      await db.rawQuery('PRAGMA journal_mode = WAL');
      await db.execute('CREATE TABLE t (v INTEGER)');
      Future<int> count(final dynamic db) async =>
          ((await db.query('t')) as List).length;
      await EdnaDatabase.snapshot(file.path, (reader) async {
        expect(await count(reader), 0);
        await db.insert('t', {'v': 1});
        expect(await count(reader), 0);
      });
      expect(await EdnaDatabase.snapshot(file.path, count), 1);
      await db.close();
    });

    test('cannot be changed by a native reader', () async {
      final db = await EdnaDatabase.open(file, OpenDatabaseOptions());
      await db.execute('CREATE TABLE t (v INTEGER)');
      await db.close();
      EdnaDatabaseNative.read(file.path, (reader) {
        expect(reader.select('SELECT * FROM t'), isEmpty);
        expect(
          () => reader.execute('INSERT INTO t VALUES (1)'),
          throwsA(isA<SqliteException>()),
        );
      });
    });
  });
}
