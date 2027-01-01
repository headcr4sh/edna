/// The rows of the tables of a [StatePart], by table and key: the values of
/// [StateTable.names], without the commander.
typedef StateRows = Map<String, Map<String, List<Object?>>>;

/// A table of `galaxy.db` which keeps a part of a commander's state, and how
/// its rows come from the JSON of the model: so a tracker needs no SQL, and
/// there is one place which tells what is stored.
///
/// Free of SQLite, because browsers load it with the session.
final class StateTable {
  const StateTable(
    this.name,
    this.columns, {
    this.at = '',
    this.index,
    this.keyed = false,
    this.children = const [],
  });

  final String name;

  /// The field of the JSON - `ship.name` for one in another - for each column
  /// and its type: `'gameMode': 'game_mode TEXT'`. The field `''` is the entry
  /// itself, `'#'` the key of an entry of a map.
  ///
  /// `BOOLEAN` keeps `true`, `false` and `null` apart. `TEXT_LIST` is a list of
  /// names in one cell, with `|` between them.
  final Map<String, String> columns;

  /// The field the rows are made of, in the JSON or the entry of the table
  /// this is a child of; `''` is all of it.
  final String at;

  /// The column which counts the entries of a list or map. `null`: one row.
  final String? index;

  /// Whether [index] is the number each entry of a map has as its key, so that
  /// the other rows stay as they are when one comes or goes.
  final bool keyed;

  /// The tables of the lists in each entry.
  final List<StateTable> children;

  bool get _isMap => columns.containsKey('#');

  static String _column(final String definition) =>
      definition.substring(0, definition.indexOf(' '));

  /// This table and those below it, with the key columns of each.
  Iterable<(StateTable, List<String>)> withKeys([
    final List<String> parents = const [],
  ]) sync* {
    final keys = [...parents, ?index];
    yield (this, keys);
    for (final child in children) {
      yield* child.withKeys(keys);
    }
  }

  /// The names of the columns, those in [keys] first.
  List<String> names(final List<String> keys) => [
    ...keys,
    ...columns.values.map(_column),
  ];

  /// Adds the rows [json] makes to [rows].
  void encode(
    final Object? json,
    final StateRows rows, [
    final List<Object?> keys = const [],
  ]) {
    final table = rows.putIfAbsent(name, () => {});
    void add(final Object? entry, final List<Object?> key, [final String? of]) {
      table[key.join(',')] = [
        ...key,
        for (final field in columns.keys)
          switch (field == '#' ? of : _get(entry, field)) {
            final bool value => value ? 1 : 0,
            final List<Object?> value => value.join('|'),
            final value => value,
          },
      ];
      for (final child in children) {
        child.encode(entry, rows, key);
      }
    }

    // Also without an entry the tables below are known to be empty.
    final node = _get(json, at);
    if (index == null) {
      if (node != null) add(node, keys);
    } else if (node is Map) {
      for (final (i, entry) in node.entries.indexed) {
        add(entry.value, [
          ...keys,
          keyed ? int.parse('${entry.key}') : i,
        ], '${entry.key}');
      }
    } else if (node is List) {
      for (final (i, entry) in node.indexed) {
        add(entry, [...keys, i]);
      }
    }
  }

  /// The JSON of the [rows] which begin with [keys], `null` if there is none
  /// and none can be told from an empty list.
  Object? decode(final StateRows rows, [final List<Object?> keys = const []]) {
    final own = [
      for (final row in rows[name]?.values ?? const <List<Object?>>[])
        if (_beginsWith(row, keys)) row,
    ];
    final depth = keys.length + (index == null ? 0 : 1);
    Object? entry(final List<Object?> row) {
      Object? value;
      final object = <String, Object?>{};
      for (final (i, MapEntry(key: field, value: definition))
          in columns.entries.indexed) {
        var cell = row[depth + i];
        if (cell == null || field == '#') continue;
        if (definition.endsWith(' BOOLEAN')) cell = cell == 1;
        if (definition.endsWith(' TEXT_LIST')) {
          cell = cell == '' ? const <String>[] : '$cell'.split('|');
        }
        if (field.isEmpty) {
          value = cell;
        } else {
          _set(object, field, cell);
        }
      }
      for (final child in children) {
        final found = child.decode(rows, row.sublist(0, depth));
        if (found != null) _set(object, child.at, found);
      }
      return value ?? object;
    }

    if (index == null) return own.isEmpty ? null : entry(own.first);
    own.sort((a, b) => (a[depth - 1]! as int).compareTo(b[depth - 1]! as int));
    if (keyed) {
      return {for (final row in own) '${row[depth - 1]}': entry(row)};
    }
    if (!_isMap) return [for (final row in own) entry(row)];
    final key = depth + columns.keys.toList().indexOf('#');
    return {for (final row in own) '${row[key]}': entry(row)};
  }

  static bool _beginsWith(final List<Object?> row, final List<Object?> keys) {
    for (var i = 0; i < keys.length; i++) {
      if (row[i] != keys[i]) return false;
    }
    return true;
  }

  static Object? _get(final Object? json, final String field) {
    if (field.isEmpty) return json;
    if (!field.contains('.')) return json is Map ? json[field] : null;
    Object? value = json;
    for (final name in field.split('.')) {
      value = value is Map ? value[name] : null;
    }
    return value;
  }

  static void _set(
    final Map<String, Object?> json,
    final String field,
    final Object? value,
  ) {
    final names = field.split('.');
    var object = json;
    for (final name in names.take(names.length - 1)) {
      object =
          object.putIfAbsent(name, () => <String, Object?>{})!
              as Map<String, Object?>;
    }
    object[names.last] = value;
  }
}
