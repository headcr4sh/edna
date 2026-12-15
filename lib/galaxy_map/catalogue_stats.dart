import 'package:flutter/foundation.dart' show immutable;

/// One snapshot of an active Spansh download and import.
@immutable
final class CatalogueStats {
  const CatalogueStats({
    required this.receivedBytes,
    required this.totalBytes,
    required this.processed,
    required this.added,
    required this.megabytesPerSecond,
    required this.systemsPerSecond,
    this.remaining,
    this.finishing = false,
  });

  final int receivedBytes;
  final int totalBytes;

  /// Valid systems in committed batches, including already known addresses.
  final int processed;
  final int added;
  final double megabytesPerSecond;
  final double systemsPerSecond;
  final Duration? remaining;
  final bool finishing;
}

typedef _Sample = ({Duration at, int received, int committed, int processed});

/// Sample once per second, independently of network chunks and SQL batches.
/// The byte offset belongs to the batch that has actually finished writing.
final class CatalogueMeter {
  CatalogueMeter(
    this.totalBytes, {
    int offset = 0,
    this.processed = 0,
    this.added = 0,
  }) : receivedBytes = offset,
       _committedBytes = offset,
       _samples = [
         (
           at: Duration.zero,
           received: offset,
           committed: offset,
           processed: processed,
         ),
       ];

  final int totalBytes;
  int receivedBytes;
  int _committedBytes;
  int processed;
  int added;
  final List<_Sample> _samples;

  // The decoder can read the last bytes before the final commit. Leave
  // room for the database checkpoint and catalogue metadata as well.
  double get progress =>
      totalBytes > 0 ? (_committedBytes / totalBytes).clamp(0.0, 0.999) : 0;

  void committed(int offset, int count, int inserted) {
    _committedBytes = offset;
    processed += count;
    added += inserted;
  }

  CatalogueStats sample(Duration elapsed, {bool finishing = false}) {
    const speedWindow = Duration(seconds: 5);
    const estimateWindow = Duration(seconds: 30);
    while (_samples.length > 1 && elapsed - _samples[1].at >= estimateWindow) {
      _samples.removeAt(0);
    }
    final start = _samples.first;
    final recent = _samples.lastWhere(
      (s) => elapsed - s.at >= speedWindow,
      orElse: () => start,
    );
    final us = (elapsed - recent.at).inMicroseconds;
    final rows = processed - recent.processed;
    final advanced = _committedBytes - start.committed;
    final left = totalBytes - _committedBytes;
    // Smooth out checkpoint pauses. Withhold an estimate during warm-up,
    // when the writer stalls or when only final database work remains.
    Duration? remaining;
    if (!finishing &&
        elapsed >= speedWindow &&
        rows > 0 &&
        advanced > 0 &&
        left > 0) {
      final seconds =
          (elapsed - start.at).inMicroseconds / Duration.microsecondsPerSecond;
      remaining = Duration(seconds: (seconds * left / advanced).ceil());
    }
    _samples.add((
      at: elapsed,
      received: receivedBytes,
      committed: _committedBytes,
      processed: processed,
    ));
    return CatalogueStats(
      receivedBytes: receivedBytes,
      totalBytes: totalBytes,
      processed: processed,
      added: added,
      // One byte per microsecond is one decimal MB/s.
      megabytesPerSecond: us > 0 ? (receivedBytes - recent.received) / us : 0,
      systemsPerSecond: us > 0 ? rows * Duration.microsecondsPerSecond / us : 0,
      remaining: remaining,
      finishing: finishing,
    );
  }
}
