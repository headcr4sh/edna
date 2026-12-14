import 'dart:async' show Timer, scheduleMicrotask, unawaited;
import 'dart:collection' show ListQueue;

import 'package:edna/debug/log_entry.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier, visibleForTesting;

export 'package:edna/debug/log_entry.dart';

/// Where the entries of the log are kept: in memory, or in the log database
/// (see `SqliteLogBackend`).
abstract interface class LogBackend {
  /// Keeps [entries], oldest first.
  Future<void> insert(final List<LogEntry> entries);

  /// The newest [limit] entries of [stream] containing [search], by their
  /// time: newest first, or with [ascending] oldest first.
  Future<List<LogEntry>> query(
    final LogStream stream, {
    final String search = '',
    final int limit = 500,
    final bool ascending = false,
  });

  /// Lets the log take at most [maxBytes] from now on.
  Future<void> limitTo(final int maxBytes);

  Future<void> close();
}

/// The log in memory: what was logged before the database was opened, in
/// tests and in the web client. Every stream keeps its newest [perStream]
/// entries.
class MemoryLogBackend implements LogBackend {
  MemoryLogBackend({this.perStream = 2000});

  final int perStream;
  final Map<LogStream, ListQueue<LogEntry>> _entries = {};

  @override
  Future<void> insert(final List<LogEntry> entries) async =>
      entries.forEach(add);

  /// Keeps [entry] at once.
  void add(final LogEntry entry) {
    final queue = _entries.putIfAbsent(entry.stream, ListQueue.new)
      ..addLast(entry);
    while (queue.length > perStream) {
      queue.removeFirst();
    }
  }

  @override
  Future<List<LogEntry>> query(
    final LogStream stream, {
    final String search = '',
    final int limit = 500,
    final bool ascending = false,
  }) async {
    // Newest first by time; equal times in the order they were logged.
    final indexed =
        [
          ...?_entries[stream],
        ].indexed.where((e) => e.$2.matches(search)).toList()..sort((a, b) {
          final byTime = b.$2.at.compareTo(a.$2.at);
          return byTime != 0 ? byTime : b.$1.compareTo(a.$1);
        });
    final newest = [for (final (_, e) in indexed.take(limit)) e];
    return ascending ? newest.reversed.toList() : newest;
  }

  /// Everything kept, oldest first, e.g. to hand it to the database.
  List<LogEntry> drain() {
    final all = [for (final q in _entries.values) ...q]
      ..sort((a, b) => a.at.compareTo(b.at));
    _entries.clear();
    return all;
  }

  /// The memory log is limited by its number of entries instead.
  @override
  Future<void> limitTo(final int maxBytes) async {}

  @override
  Future<void> close() async {}
}

/// The log of E.D.N.A.: what the app says (the stream [LogStream.app]) and
/// every request to the services it talks to, with the answer.
///
/// Entries are collected and written in batches about once a second, so that
/// logging never waits for the disk. Until [useBackend] hands over the
/// database, they are kept in memory.
class LogStore extends ChangeNotifier {
  LogStore._();

  @visibleForTesting
  LogStore.forTesting();

  static final LogStore instance = LogStore._();

  LogBackend _backend = MemoryLogBackend();
  final List<LogEntry> _pending = [];
  Timer? _flushTimer;
  bool _flushing = false;

  /// The most entries waiting to be written; beyond it the oldest are
  /// dropped rather than letting memory grow while the disk is stuck.
  static const int maxPending = 5000;

  /// How long entries wait to be written together.
  static Duration flushDelay = const Duration(seconds: 1);

  LogBackend get backend => _backend;

  /// Logs [message] in [stream].
  void add(
    final LogStream stream,
    final String message, {
    final LogLevel level = LogLevel.info,
    final String? detail,
    final DateTime? at,
  }) => addEntry(
    LogEntry(
      stream: stream,
      level: level,
      message: message,
      detail: detail,
      at: at,
    ),
  );

  /// Hears of every entry as it is logged, see `Telemetry`.
  void Function(LogEntry entry)? tap;

  /// Hears of every entry as well while E.D.N.A. starts, see `StartupLog`.
  void Function(LogEntry entry)? mirror;

  void addEntry(final LogEntry logged) {
    final entry = logged.bounded();
    tap?.call(entry);
    mirror?.call(entry);
    // In memory, no timer is needed: tests end with none left running.
    if (_backend case final MemoryLogBackend memory) {
      memory.add(entry);
      _notifySoon();
      return;
    }
    _pending.add(entry);
    if (_pending.length > maxPending) {
      _pending.removeRange(0, _pending.length - maxPending);
    }
    _flushTimer ??= Timer(flushDelay, () => unawaited(flush()));
  }

  bool _notifying = false;

  /// Tells the listeners once the current work is done: an entry may be
  /// logged while a widget is built.
  void _notifySoon() {
    if (_notifying) return;
    _notifying = true;
    scheduleMicrotask(() {
      _notifying = false;
      notifyListeners();
    });
  }

  /// Writes what is waiting.
  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_flushing || _pending.isEmpty) return;
    _flushing = true;
    final batch = List<LogEntry>.of(_pending);
    _pending.clear();
    try {
      await _backend.insert(batch);
    } on Object {
      // The log must never take the app down; what could not be written is
      // lost.
    } finally {
      _flushing = false;
    }
    _notifySoon();
    if (_pending.isNotEmpty) {
      _flushTimer ??= Timer(flushDelay, () => unawaited(flush()));
    }
  }

  /// The newest [limit] entries of [stream], those waiting to be written
  /// included, see [LogBackend.query].
  Future<List<LogEntry>> query(
    final LogStream stream, {
    final String search = '',
    final int limit = 500,
    final bool ascending = false,
  }) async {
    await flush();
    return _backend.query(
      stream,
      search: search,
      limit: limit,
      ascending: ascending,
    );
  }

  /// The most entries a client gets at once, see [answer].
  static const int maxAnswer = 500;

  /// The entries a client asked its server for, see `DataKind.logs`.
  Future<List<Map<String, Object?>>> answer(
    final Map<String, Object?> params,
  ) async => [
    for (final entry in await query(
      LogStream.byName(params['stream'] as String?),
      search: '${params['search'] ?? ''}',
      limit: ((params['limit'] as num?)?.toInt() ?? maxAnswer).clamp(
        1,
        maxAnswer,
      ),
      ascending: params['ascending'] == true,
    ))
      entry.toJson(),
  ];

  int? _maxBytes;

  /// Lets the log database take at most [maxBytes], now and once opened.
  Future<void> limitTo(final int maxBytes) async {
    if (_maxBytes == maxBytes) return;
    _maxBytes = maxBytes;
    await flush();
    await _backend.limitTo(maxBytes);
  }

  /// Keeps the log in [backend] from now on, with what was logged so far.
  Future<void> useBackend(final LogBackend backend) async {
    if (_maxBytes case final max?) await backend.limitTo(max);
    final previous = _backend;
    _backend = backend;
    if (previous is MemoryLogBackend) {
      await backend.insert(previous.drain());
    }
    await previous.close();
    await flush();
  }

  /// Back to an empty log in memory.
  @visibleForTesting
  Future<void> reset() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    _pending.clear();
    await _backend.close();
    _backend = MemoryLogBackend();
  }
}
