import 'dart:math' show min;

import 'package:sqflite_common_ffi/sqflite_ffi.dart' show Batch;

/// sqflite prepares each statement in a batch separately. Share the INSERT
/// and its conflict handling across rows while preserving their order.
final class ScanRows {
  ScanRows(this._batch, this._insert, this._conflict);

  final Batch _batch;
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
      _batch.execute('$_insert VALUES $values $_conflict', [
        for (final fields in _rows.getRange(start, end)) ...fields,
      ]);
    }
    _rows.clear();
  }
}
