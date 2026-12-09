import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show ChangeNotifier, visibleForTesting;

/// An error which happened in this run of E.D.N.A., however often.
final class ErrorRecord {
  ErrorRecord._(
    this.signature,
    this.message,
    this.source,
    this.stack,
    this.first,
  ) : last = first;

  /// What makes two errors the same: their source, type, message and where
  /// they were thrown.
  final String signature;
  final String message;
  final String source;
  final String? stack;
  final DateTime first;
  DateTime last;
  int count = 1;
}

/// The errors of this run of the app, each once with how often it happened.
///
/// Kept in memory only: a new run starts with none.
class ErrorLog extends ChangeNotifier {
  ErrorLog._();

  @visibleForTesting
  ErrorLog.forTesting();

  static final ErrorLog instance = ErrorLog._();

  /// The most different errors kept; the one seen least recently goes first.
  static const int maxRecords = 200;

  final Map<String, ErrorRecord> _records = {};

  /// The errors, the one which happened last first.
  List<ErrorRecord> get records =>
      _records.values.toList()..sort((a, b) => b.last.compareTo(a.last));

  /// How many errors happened, repetitions included.
  int get total => _records.values.fold(0, (n, r) => n + r.count);

  /// Notes [error], thrown at [stack], which happened in [source].
  void record(
    final Object error,
    final StackTrace? stack, {
    final String source = 'E.D.N.A.',
    final DateTime? at,
  }) {
    final now = at ?? DateTime.now();
    final message = '$error'.trim();
    final trace = stack?.toString().trim();
    final frame = trace == null || trace.isEmpty ? '' : trace.split('\n').first;
    final signature = '$source\n${error.runtimeType}\n$message\n$frame';
    final known = _records[signature];
    if (known != null) {
      known
        ..count += 1
        ..last = now;
    } else {
      if (_records.length >= maxRecords) {
        final stalest = _records.values.reduce(
          (a, b) => a.last.isBefore(b.last) ? a : b,
        );
        _records.remove(stalest.signature);
      }
      _records[signature] = ErrorRecord._(
        signature,
        message.isEmpty ? '${error.runtimeType}' : message,
        source,
        trace == null || trace.isEmpty ? null : trace,
        now,
      );
    }
    _notifySoon();
  }

  bool _notifying = false;

  // An error may be noted while a widget is built.
  void _notifySoon() {
    if (_notifying) return;
    _notifying = true;
    scheduleMicrotask(() {
      _notifying = false;
      notifyListeners();
    });
  }

  @visibleForTesting
  void clear() {
    _records.clear();
    notifyListeners();
  }
}
