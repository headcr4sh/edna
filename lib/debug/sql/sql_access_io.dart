import 'dart:async' show Completer, Timer;
import 'dart:convert' show ascii;
import 'dart:ffi' show Pointer;
import 'dart:io' show Directory, File;
import 'dart:isolate' show Isolate, ReceivePort, SendPort;
import 'dart:typed_data' show Uint8List;

import 'package:edna/data/edna_database_native.dart' show EdnaDatabaseNative;
import 'package:edna/debug/sql/sql_model.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:path/path.dart' show basename;
import 'package:sqlite3/sqlite3.dart'
    show Database, SqlError, SqliteException, StatementParameters, sqlite3;

final SqlAccess sqlAccess = SqlFiles(() => ednaDataFile('edna.db').parent);

/// The databases in [directory].
class SqlFiles implements SqlAccess {
  const SqlFiles(this.directory);

  final Directory Function() directory;

  static const _magic = 'SQLite format 3';

  @override
  Future<List<SqlDatabaseFile>> databases() async {
    final dir = directory();
    if (!await dir.exists()) return const [];
    final found = <SqlDatabaseFile>[];
    await for (final file in dir.list()) {
      if (file is! File) continue;
      try {
        // By what they are, not by what they are called.
        final start = await file
            .openRead(0, _magic.length)
            .expand((b) => b)
            .toList();
        if (ascii.decode(start, allowInvalid: true) != _magic) continue;
        found.add(
          SqlDatabaseFile(
            name: basename(file.path),
            path: file.path,
            bytes: await file.length(),
          ),
        );
      } on Object {
        // Gone meanwhile, or not to be read: not listed.
      }
    }
    return found..sort((final a, final b) => a.name.compareTo(b.name));
  }

  @override
  Future<SqlConnection> open(final SqlDatabaseFile file) =>
      _Connection.open(file.path);
}

enum _Op { tables, check, run }

/// A connection of an isolate of its own, so that a long statement holds up
/// nothing else.
class _Connection implements SqlConnection {
  _Connection._(this._handle, this._commands);

  /// A view of the connection of the worker, for [Database.interrupt] alone:
  /// the one thing SQLite allows from another thread meanwhile.
  final Database _handle;
  final SendPort _commands;
  final Map<int, Completer<Object?>> _pending = {};
  int _next = 0;
  Timer? _cancelling;
  bool _running = false;
  bool _closed = false;

  static Future<_Connection> open(final String path) async {
    final answers = ReceivePort();
    final opened = Completer<_Connection>();
    _Connection? connection;
    answers.listen((final message) {
      switch (message) {
        case (final int address, final SendPort commands):
          connection = _Connection._(
            sqlite3.fromPointer(Pointer.fromAddress(address), borrowed: true),
            commands,
          );
          opened.complete(connection);
        case (final int id, final Object? value, final SqlIssue? issue):
          final waiting = connection?._pending.remove(id);
          issue == null
              ? waiting?.complete(value)
              : waiting?.completeError(issue);
        case final SqlIssue issue:
          answers.close();
          opened.completeError(issue);
        // The isolate has ended - or failed, which it should not.
        default:
          answers.close();
          final ended = SqlIssue(
            SqlIssueKind.sqlite,
            message: message is List ? '${message.first}' : '',
          );
          if (!opened.isCompleted) opened.completeError(ended);
          connection?._end(ended);
      }
    });
    await Isolate.spawn(
      _serve,
      (answers.sendPort, path),
      onError: answers.sendPort,
      onExit: answers.sendPort,
      debugName: 'sql',
    );
    return opened.future;
  }

  void _end(final SqlIssue issue) {
    _closed = true;
    for (final waiting in _pending.values) {
      waiting.completeError(issue);
    }
    _pending.clear();
  }

  Future<Object?> _ask(
    final _Op op, [
    final String sql = '',
    final int offset = 0,
    final int limit = 0,
  ]) {
    if (_closed) {
      return Future.error(const SqlIssue(SqlIssueKind.cancelled));
    }
    final id = _next++;
    final answer = _pending[id] = Completer<Object?>();
    _commands.send((id, op, sql, offset, limit));
    return answer.future;
  }

  @override
  Future<List<SqlTable>> tables() async =>
      (await _ask(_Op.tables))! as List<SqlTable>;

  @override
  Future<SqlIssue?> check(final String sql) async {
    try {
      await _ask(_Op.check, sql);
      return null;
    } on SqlIssue catch (issue) {
      return issue;
    }
  }

  @override
  Future<SqlPage> run(
    final String sql, {
    final int offset = 0,
    final int limit = 100,
  }) async {
    _running = true;
    try {
      return (await _ask(_Op.run, sql, offset, limit))! as SqlPage;
    } finally {
      _running = false;
      _cancelling?.cancel();
      _cancelling = null;
    }
  }

  @override
  void cancel() {
    if (!_running || _cancelling != null) return;
    // Again and again until it has stopped: an interrupt is lost if the
    // statement has not started yet.
    _handle.interrupt();
    _cancelling = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _handle.interrupt(),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    cancel();
    // Only now that nothing interrupts it any more may the connection go.
    await Future.wait([
      for (final waiting in _pending.values)
        waiting.future.then<void>((_) {}, onError: (Object _) {}),
    ]);
    if (_closed) return;
    _closed = true;
    _handle.close();
    _commands.send(null);
  }
}

/// The isolate of a [_Connection].
void _serve(final (SendPort, String) start) {
  final (answers, path) = start;
  final Database db;
  try {
    db = EdnaDatabaseNative.openReader(
      path,
      busyTimeout: const Duration(seconds: 3),
    )..execute('PRAGMA query_only = ON');
  } on Object catch (error) {
    answers.send(
      SqlIssue(
        SqlIssueKind.sqlite,
        message: error is SqliteException ? error.message : '$error',
      ),
    );
    return;
  }
  final commands = ReceivePort();
  answers.send((db.handle.address, commands.sendPort));
  commands.listen((final message) {
    if (message is! (int, _Op, String, int, int)) {
      commands.close();
      db.close();
      return;
    }
    final (id, op, sql, offset, limit) = message;
    try {
      final Object? value = switch (op) {
        _Op.tables => _tables(db),
        _Op.check => _select(db, sql, null),
        _Op.run => _select(db, sql, (offset, limit)),
      };
      answers.send((id, value, null));
    } on SqliteException catch (e) {
      answers.send((
        id,
        null,
        e.resultCode == SqlError.SQLITE_INTERRUPT
            ? const SqlIssue(SqlIssueKind.cancelled)
            : sqliteIssue(sql, e.message, e.offset),
      ));
    } on SqlIssue catch (issue) {
      answers.send((id, null, issue));
    } on Object catch (error) {
      answers.send((
        id,
        null,
        SqlIssue(SqlIssueKind.sqlite, message: '$error'),
      ));
    }
  });
}

List<SqlTable> _tables(final Database db) => [
  for (final row in db.select(
    "SELECT name FROM sqlite_schema WHERE type IN ('table', 'view') "
    r"AND name NOT LIKE 'sqlite\_%' ESCAPE '\' ORDER BY name COLLATE NOCASE",
  ))
    SqlTable('${row['name']}', _columns(db, '${row['name']}')),
];

List<SqlColumn> _columns(final Database db, final String table) {
  try {
    return [
      for (final row in db.select(
        'SELECT name, type FROM pragma_table_xinfo(?) WHERE hidden <> 1',
        [table],
      ))
        SqlColumn('${row['name']}', '${row['type']}'),
    ];
  } on SqliteException {
    // A view of something which is gone.
    return const [];
  }
}

/// Runs [sql] for a [page] (from, at most), or - without one - only prepares
/// it, which finds what is wrong with it.
SqlPage? _select(final Database db, final String sql, final (int, int)? page) {
  if (refusedSql(sql) case final issue?) throw issue;
  final watch = Stopwatch()..start();
  final statement = db.prepare(sql);
  try {
    // `WITH ... INSERT`: the database is open for reading only, but say so.
    if (!statement.isReadOnly) throw const SqlIssue(SqlIssueKind.notSelect);
    if (page == null) return null;
    final (offset, limit) = page;
    final cursor = statement.iterateWith(
      StatementParameters(List.filled(statement.parameterCount, null)),
    );
    final rows = <List<Object?>>[];
    var hasMore = false;
    for (var i = 0; cursor.moveNext(); i++) {
      if (i < offset) continue;
      if (rows.length == limit) {
        hasMore = true;
        break;
      }
      rows.add([for (final value in cursor.current.values) _shown(value)]);
    }
    return SqlPage(
      columns: cursor.columnNames,
      rows: rows,
      hasMore: hasMore,
      elapsed: watch.elapsed,
    );
  } finally {
    statement.close();
  }
}

/// The most of a value which is sent and shown.
const _maxText = 10000;
const _maxBytes = 256;

Object? _shown(final Object? value) => switch (value) {
  final Uint8List bytes => SqlCut(
    [for (final b in bytes.take(_maxBytes)) b.toRadixString(16).padLeft(2, '0')]
        .join(),
    bytes.length,
    blob: true,
  ),
  final String text when text.length > _maxText => SqlCut(
    text.substring(0, _maxText),
    text.length,
  ),
  _ => value,
};
