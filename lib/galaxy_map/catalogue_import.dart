part of 'star_catalogue.dart';

typedef _Block = ({List<String> rows, int offset, GzipPoint? point});

/// Only fetch input on demand. A negative acknowledgement lets the reader
/// release its native buffers on cancellation, including a failed SQL write.
Stream<_Block> _records(Stream<List<int>> source, GzipPoint? resume) async* {
  final incoming = ReceivePort();
  final input = StreamIterator(source);
  try {
    await Isolate.spawn(
      _readDump,
      (incoming.sendPort, resume),
      onError: incoming.sendPort,
      onExit: incoming.sendPort,
    );
    await for (final message in incoming) {
      if (message is SendPort) {
        Object? reply = false;
        try {
          if (await input.moveNext()) {
            final bytes = input.current;
            reply = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
          } else {
            reply = null;
          }
        } finally {
          message.send(reply);
        }
      } else if (message is (_Block, SendPort)) {
        var more = false;
        try {
          yield message.$1;
          more = true;
        } finally {
          message.$2.send(more);
        }
      } else if (message == true) {
        return;
      } else {
        throw FormatException('Invalid Spansh dump: ${_workerError(message)}');
      }
    }
  } finally {
    incoming.close();
    await input.cancel();
  }
}

String _workerError(Object? error) =>
    error is List && error.isNotEmpty ? '${error.first}' : 'Worker stopped';

class _Lines implements Sink<String> {
  _Lines(this.started);

  bool started;
  bool complete = false;
  List<String> rows = [];

  @override
  void add(String line) {
    final text = line.trim();
    if (text.isEmpty) return;
    if (!started && text == '[') {
      started = true;
    } else if (started && !complete && text == ']') {
      complete = true;
    } else if (started && !complete && text.startsWith('{')) {
      rows.add(text);
    } else {
      throw const FormatException('Unexpected data in Spansh dump');
    }
  }

  @override
  void close() {
    if (!complete) throw const FormatException('Incomplete Spansh dump');
  }
}

Future<void> _readDump((SendPort, GzipPoint?) args) async {
  final (parent, resume) = args;
  final lines = _Lines(resume != null);
  final sink = utf8.decoder.startChunkedConversion(
    const LineSplitter().startChunkedConversion(lines),
  );
  // A block boundary may be inside a JSON record or even a UTF-8 character.
  // Replay only that unfinished line from the saved decompression window.
  if (resume != null) {
    final window = resume.window;
    sink.add(Uint8List.sublistView(window, window.lastIndexOf(10) + 1));
  }
  final gzip = CatalogueGzip(resume);
  Future<bool> send(GzipPoint? point) async {
    final ack = ReceivePort();
    parent.send((
      (rows: lines.rows, offset: gzip.offset, point: point),
      ack.sendPort,
    ));
    lines.rows = [];
    return await ack.first == true;
  }

  try {
    while (true) {
      final reply = ReceivePort();
      parent.send(reply.sendPort);
      final chunk = await reply.first;
      if (chunk == false) return;
      if (chunk == null) break;
      for (final bytes in gzip.decode(chunk as Uint8List)) {
        sink.add(bytes);
        // Keep batches close to 10,000 rows, ending at a DEFLATE block
        // whenever possible. Very large blocks must not grow the queue.
        if (lines.rows.length >= 10000 &&
            (gzip.atBoundary || lines.rows.length >= 12000)) {
          final point = gzip.atBoundary && !lines.complete
              ? gzip.checkpoint()
              : null;
          if (!await send(
            point != null && point.window.contains(10) ? point : null,
          )) {
            return;
          }
        }
      }
    }
    gzip.finish();
    sink.close();
    if (lines.rows.isNotEmpty && !await send(null)) return;
  } finally {
    gzip.close();
  }
  parent.send(true);
}

/// Keep the sector-name cache warm across batches. All workers are stateless
/// with respect to the database. Only the shared writer commits their output.
Future<void> _parseRecords(SendPort parent) async {
  final inbox = ReceivePort();
  final seen = <int>{};
  parent.send(inbox.sendPort);
  await for (final message in inbox) {
    final rows = message as List<String>;
    parent.send(
      VisitedSystems.encodeCatalogueBatch(
        rows.map(StarCatalogue.parseDumpLine).whereType<GalaxySystem>(),
        seenSectors: seen,
      ),
    );
  }
}

/// One outstanding block per parser.
class _Parser {
  final _replies = ReceivePort();
  late final _results = StreamIterator<Object?>(_replies);
  Isolate? _worker;
  late final SendPort input;

  Future<void> start() async {
    _worker = await Isolate.spawn(
      _parseRecords,
      _replies.sendPort,
      onError: _replies.sendPort,
      onExit: _replies.sendPort,
    );
    input = await _next<SendPort>();
  }

  Future<T> _next<T>() async {
    if (await _results.moveNext() && _results.current is T) {
      return _results.current as T;
    }
    throw FormatException(
      'Invalid Spansh system: ${_workerError(_results.current)}',
    );
  }

  Future<CatalogueBatch> result() => _next<CatalogueBatch>();

  void close() {
    _worker?.kill(priority: Isolate.immediate);
    _replies.close();
  }
}

typedef _Prepared = ({CatalogueBatch batch, int offset, GzipPoint? point});

/// Keep the writer busy without waiting for a full group. Only blocks
/// already prepared in file order can share the next transaction.
Future<void> _processCatalogue(
  Stream<List<int>> input,
  CatalogueWrite write,
  CatalogueMeter meter,
  bool Function() cancelled,
  void Function() abort,
  GzipPoint? resume,
  Future<void> Function(GzipPoint) checkpoint,
) async {
  const capacity = 4;
  // About 180,000 systems per write under backpressure. Bound both the
  // waiting group and the time other users of the shared writer must wait.
  const maxReady = 18;
  final workers = <_Parser>[];
  final pending = Queue<Future<void>>();
  var index = 0;
  final source = input.map((chunk) {
    meter.receivedBytes += chunk.length;
    return chunk;
  });
  var ready = <_Prepared>[];
  var written = Future<void>.value();
  var room = written;
  Future<void> commit() async {
    final group = ready;
    ready = [];
    if (cancelled()) return;
    final added = await write([for (final item in group) item.batch]);
    for (final (i, item) in group.indexed) {
      meter.committed(item.offset, item.batch.cells.length, added[i]);
      if (item.point case final point?) await checkpoint(point);
    }
  }

  var parsed = Future<void>.value();
  try {
    try {
      await for (final block in _records(source, resume)) {
        if (cancelled()) break;
        if (workers.length < capacity) {
          final parser = _Parser();
          workers.add(parser);
          await parser.start();
        }
        final worker = workers[index++ % capacity];
        worker.input.send(block.rows);
        parsed = parsed.then((_) async {
          if (cancelled()) return;
          final batch = await worker.result();
          if (cancelled()) return;
          ready.add((batch: batch, offset: block.offset, point: block.point));
          if (ready.length == 1) {
            // The queue is free again as soon as the previous write finishes
            // and commit takes ownership of this group.
            room = written;
            written = written.then((_) => commit());
            written.then<void>((_) {}, onError: (Object _) => abort());
          }
          if (ready.length >= maxReady) await room;
        });
        // Interrupt an in-flight network read on failure. The original
        // error is propagated by awaiting the chain below.
        parsed.then<void>((_) {}, onError: (Object _) => abort());
        pending.add(parsed);
        if (pending.length == capacity) await pending.removeFirst();
        if (cancelled()) break;
      }
    } finally {
      try {
        await parsed;
      } finally {
        await written;
      }
    }
  } finally {
    for (final worker in workers) {
      worker.close();
    }
  }
}
