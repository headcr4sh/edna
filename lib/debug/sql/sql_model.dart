/// The databases E.D.N.A. keeps on this device, for the debug page: read and
/// never written. See `sql_access_io.dart` for how they are read.
library;

import 'dart:convert' show utf8;

/// A database on this device.
final class SqlDatabaseFile {
  const SqlDatabaseFile({
    required this.name,
    required this.path,
    required this.bytes,
  });

  final String name;
  final String path;

  /// The size of the file.
  final int bytes;
}

final class SqlColumn {
  const SqlColumn(this.name, [this.type = '']);

  final String name;

  /// As declared, e.g. `INTEGER`; may be empty.
  final String type;
}

/// A table or a view.
final class SqlTable {
  const SqlTable(this.name, this.columns);

  final String name;
  final List<SqlColumn> columns;
}

/// A value too long to be shown, or one which is no text: its beginning.
final class SqlCut {
  const SqlCut(this.text, this.length, {this.blob = false});

  final String text;

  /// The length of all of it: characters, or bytes of a [blob].
  final int length;
  final bool blob;

  @override
  String toString() => '$text…';
}

/// Some rows of an answer.
final class SqlPage {
  const SqlPage({
    required this.columns,
    required this.rows,
    required this.hasMore,
    required this.elapsed,
  });

  final List<String> columns;

  /// `null`, `int`, `double`, `String` or [SqlCut].
  final List<List<Object?>> rows;
  final bool hasMore;
  final Duration elapsed;
}

enum SqlIssueKind {
  /// What SQLite says, see [SqlIssue.message].
  sqlite,

  /// Only SELECT statements are run.
  notSelect,

  /// More than one statement.
  several,

  /// Stopped by the player.
  cancelled,
}

/// Why a statement cannot be run, and - if it is known - where in it.
final class SqlIssue implements Exception {
  const SqlIssue(this.kind, {this.message = '', this.start, this.end});

  final SqlIssueKind kind;
  final String message;

  /// The part of the statement which is wrong.
  final int? start, end;

  @override
  String toString() => message.isEmpty ? kind.name : message;
}

/// One open database. One statement runs at a time.
abstract interface class SqlConnection {
  Future<List<SqlTable>> tables();

  /// What is wrong with [sql], `null` if it could be run. It is not run.
  Future<SqlIssue?> check(String sql);

  /// The rows of [sql] from [offset] on, at most [limit]; throws [SqlIssue].
  Future<SqlPage> run(String sql, {int offset, int limit});

  /// Stops the statement which is running, however busy SQLite is with it:
  /// its [run] throws [SqlIssueKind.cancelled].
  void cancel();

  /// Stops what is running and closes the database.
  Future<void> close();
}

/// The databases of this device.
abstract interface class SqlAccess {
  Future<List<SqlDatabaseFile>> databases();
  Future<SqlConnection> open(SqlDatabaseFile file);
}

enum SqlTokenKind { comment, string, name, keyword, number, symbol }

typedef SqlToken = ({SqlTokenKind kind, int start, int end});

final _token = RegExp(
  r'''(--[^\n]*|/\*[\s\S]*?(?:\*/|$))|('(?:[^']|'')*(?:'|$))|'''
  r'''("(?:[^"]|"")*(?:"|$)|`[^`]*(?:`|$)|\[[^\]]*(?:\]|$))|'''
  r'''((?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?|0[xX][0-9a-fA-F]+)|'''
  r'''([A-Za-z_\u0080-\uffff][\w$\u0080-\uffff]*)|(\S)''',
);

/// The words of a query which are highlighted.
const _keywords = {
  'all', 'and', 'as', 'asc', 'between', 'by', 'case', 'cast', 'collate', //
  'cross', 'current', 'desc', 'distinct', 'else', 'end', 'escape', 'except',
  'exists', 'filter', 'first', 'following', 'from', 'full', 'glob', 'group',
  'having', 'in', 'indexed', 'inner', 'intersect', 'is', 'isnull', 'join',
  'last', 'left', 'like', 'limit', 'match', 'materialized', 'natural', 'not',
  'notnull', 'null', 'nulls', 'offset', 'on', 'or', 'order', 'outer', 'over',
  'partition', 'preceding', 'range', 'recursive', 'regexp', 'right', 'row',
  'rows', 'select', 'then', 'unbounded', 'union', 'using', 'values', 'when',
  'where', 'window', 'with', 'without',
};

/// The parts of [sql], without the space between them.
List<SqlToken> sqlTokens(final String sql) => [
  for (final m in _token.allMatches(sql))
    (
      kind: m[1] != null
          ? SqlTokenKind.comment
          : m[2] != null
          ? SqlTokenKind.string
          : m[3] != null
          ? SqlTokenKind.name
          : m[4] != null
          ? SqlTokenKind.number
          : m[5] != null
          ? _keywords.contains(m[5]!.toLowerCase())
                ? SqlTokenKind.keyword
                : SqlTokenKind.name
          : SqlTokenKind.symbol,
      start: m.start,
      end: m.end,
    ),
];

/// What is wrong with [sql] before SQLite looks at it: only a single
/// `SELECT` (or `WITH ... SELECT`) is run. `null` if nothing is.
SqlIssue? refusedSql(final String sql) {
  final tokens = [
    for (final t in sqlTokens(sql))
      if (t.kind != SqlTokenKind.comment) t,
  ];
  String text(final SqlToken t) => sql.substring(t.start, t.end);
  if (tokens.isEmpty) return const SqlIssue(SqlIssueKind.notSelect);
  final first = tokens.first;
  if (!const {'select', 'with'}.contains(text(first).toLowerCase())) {
    return SqlIssue(SqlIssueKind.notSelect, start: first.start, end: first.end);
  }
  final end = tokens.indexWhere((final t) => text(t) == ';');
  if (end >= 0 && end < tokens.length - 1) {
    return SqlIssue(
      SqlIssueKind.several,
      start: tokens[end + 1].start,
      end: tokens.last.end,
    );
  }
  return null;
}

/// The issue SQLite reports with [message] in [sql], at [byteOffset] of its
/// UTF-8 if it tells: it does not for a missing table, which is looked up.
SqlIssue sqliteIssue(
  final String sql,
  final String message,
  final int? byteOffset,
) {
  final tokens = sqlTokens(sql)
    ..removeWhere((final t) => t.kind == SqlTokenKind.comment);
  SqlToken? at;
  if (message.startsWith('incomplete input')) {
    at = tokens.lastOrNull;
  } else if (byteOffset != null && byteOffset >= 0) {
    final bytes = utf8.encode(sql);
    if (byteOffset < bytes.length) {
      final offset = utf8
          .decode(bytes.sublist(0, byteOffset), allowMalformed: true)
          .length;
      at = tokens.where((final t) => t.end > offset).firstOrNull;
    }
  } else if (RegExp(r'^no such \w+(?: \w+)*: (.+)$').firstMatch(message)
      case final m?) {
    final missing = m[1]!.split('.').last.toLowerCase();
    at = tokens
        .where(
          (final t) =>
              t.kind == SqlTokenKind.name &&
              sql
                      .substring(t.start, t.end)
                      .replaceAll(RegExp(r'^["`\[]|["`\]]$'), '')
                      .toLowerCase() ==
                  missing,
        )
        .firstOrNull;
  }
  // All of `ship.nme`, not only the table.
  final name = message.split(': ').last;
  return SqlIssue(
    SqlIssueKind.sqlite,
    message: message,
    start: at?.start,
    end: at != null && name.contains('.') && sql.startsWith(name, at.start)
        ? at.start + name.length
        : at?.end,
  );
}

/// How a column is compared with the value of a [SqlFilter].
enum SqlOperator {
  contains,
  equals,
  differs,
  less,
  greater,
  isNull,
  notNull;

  bool get needsValue => this != isNull && this != notNull;
}

final class SqlFilter {
  const SqlFilter(this.column, this.operator, [this.value = '']);

  final SqlColumn column;
  final SqlOperator operator;
  final String value;

  String get _sql {
    final name = _quoteName(column.name);
    // A number for all but text: SQLite sorts every text after every number.
    final value =
        !RegExp('CHAR|CLOB|TEXT', caseSensitive: false).hasMatch(column.type) &&
            RegExp(r'^-?\d+(\.\d+)?$').hasMatch(this.value.trim())
        ? this.value.trim()
        : _quoteText(this.value);
    return switch (operator) {
      SqlOperator.contains =>
        '$name LIKE ${_quoteText('%${this.value.replaceAllMapped(RegExp(r'[%_\\]'), (final m) => '\\${m[0]}')}%')}'
            r" ESCAPE '\'",
      SqlOperator.equals => '$name = $value',
      SqlOperator.differs => '$name IS NOT $value',
      SqlOperator.less => '$name < $value',
      SqlOperator.greater => '$name > $value',
      SqlOperator.isNull => '$name IS NULL',
      SqlOperator.notNull => '$name IS NOT NULL',
    };
  }
}

String _quoteName(final String name) => '"${name.replaceAll('"', '""')}"';
String _quoteText(final String text) => "'${text.replaceAll("'", "''")}'";

/// The rows of [table] which pass all [filters], sorted by [orderBy].
String browseSql(
  final SqlTable table, {
  final List<SqlFilter> filters = const [],
  final String? orderBy,
  final bool descending = false,
}) => [
  'SELECT * FROM ${_quoteName(table.name)}',
  if (filters.isNotEmpty)
    'WHERE ${filters.map((final f) => f._sql).join('\n  AND ')}',
  if (orderBy != null)
    'ORDER BY ${_quoteName(orderBy)}${descending ? ' DESC' : ''}',
].join('\n');
