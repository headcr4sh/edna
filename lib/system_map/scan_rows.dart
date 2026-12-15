import 'dart:math' show min;

/// Append a scan statement to a live batch or run it on the startup writer.
typedef ScanWrite = void Function(String sql, List<Object?> args);

/// sqflite prepares each statement in a batch separately. Share the INSERT
/// and its conflict handling across rows while preserving their order.
final class ScanRows {
  ScanRows(this._write, this._insert, this._conflict);

  final ScanWrite _write;
  final String _insert;
  final String _conflict;
  final _rows = <List<Object?>>[];

  void add(List<Object?> row) => _rows.add(row);

  void flush() {
    if (_rows.isEmpty) return;
    final columns = _rows.first.length;
    final row = '(${List.filled(columns, '?').join(',')})';
    // Split only at flush time so parent inserts cannot overtake scans.
    // Keep each statement within the variable limit of older SQLite builds.
    final limit = 999 ~/ columns;
    for (var start = 0; start < _rows.length; start += limit) {
      final end = min(start + limit, _rows.length);
      final values = List.filled(end - start, row).join(',');
      _write('$_insert VALUES $values $_conflict', [
        for (final fields in _rows.getRange(start, end)) ...fields,
      ]);
    }
    _rows.clear();
  }
}
