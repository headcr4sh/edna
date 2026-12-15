import 'dart:async' show Completer, StreamController, Timer, unawaited;
import 'dart:io' show File, FileMode, FileSystemException, RandomAccessFile;
import 'dart:math' show max, min;
import 'dart:typed_data' show Uint8List;

const _defaultBufferSize = 8192;
const _defaultReadTimeout = Duration(milliseconds: 100);

final _posRegex = RegExp(r'^(?<pfx>\+?)(?<num>\d+)$');

const _newline = 0x0A;

enum _PositionMode {
  bytes,
  lines;

  @override
  String toString() => name;
}

/// Where a tailer starts to read, as given to [FileTailer]: like the
/// arguments of `tail -c` and `tail -n`, `NUM` counts from the end of the file
/// and `+NUM` from its start.
class _StartPosition {
  final _PositionMode mode;

  /// Whether [count] is counted from the start of the file (`+NUM`).
  final bool fromStart;
  final int count;

  const _StartPosition(this.mode, this.fromStart, this.count);

  factory _StartPosition.parse({final String? bytes, final String? lines}) {
    // Like tail, the last ten lines unless something else was asked for.
    if (bytes == null && lines == null) {
      return const _StartPosition(_PositionMode.lines, false, 10);
    }
    if (bytes != null && lines != null) {
      throw ArgumentError(
        'Either "bytes" or "lines" must be specified, not both.',
      );
    }
    final mode = bytes != null ? _PositionMode.bytes : _PositionMode.lines;
    final desc = _posRegex.firstMatch((bytes ?? lines)!);
    // Too many digits for an int is malformed, too.
    final count = int.tryParse(desc?.namedGroup('num') ?? '');
    if (desc == null || count == null) {
      throw ArgumentError('Argument $mode must match format `[+]NUM`');
    }
    return _StartPosition(mode, desc.namedGroup('pfx') == '+', count);
  }

  /// The byte offset in [file] to start reading at. A file which does not
  /// exist yet is read from its start, once it does.
  Future<int> resolve(final RandomAccessFile file) async {
    final length = await file.length();
    switch (mode) {
      case _PositionMode.bytes:
        return fromStart ? min(count, length) : max(length - count, 0);
      case _PositionMode.lines:
        return fromStart
            ? _startOfLine(file, length, count)
            : _startOfLastLines(file, length, count);
    }
  }

  /// Where line number [line] (counted from 1, as `tail -n +NUM` does)
  /// starts; the end of the file if it has fewer lines.
  static Future<int> _startOfLine(
    final RandomAccessFile file,
    final int length,
    final int line,
  ) async {
    if (line <= 1) return 0;
    final buf = Uint8List(_defaultBufferSize);
    var newlines = 0;
    var pos = 0;
    await file.setPosition(0);
    while (pos < length) {
      final read = await file.readInto(buf);
      if (read == 0) break;
      for (var i = 0; i < read; i++) {
        if (buf[i] == _newline && ++newlines == line - 1) {
          return pos + i + 1;
        }
      }
      pos += read;
    }
    return length;
  }

  /// Where the last [lines] lines of the file start. A newline which ends the
  /// file does not start another (empty) line, just as with `tail -n`.
  static Future<int> _startOfLastLines(
    final RandomAccessFile file,
    final int length,
    final int lines,
  ) async {
    if (lines == 0) return length;
    final buf = Uint8List(_defaultBufferSize);
    var newlines = 0;
    var end = length;
    // The newline ending the last line does not count.
    var skipLast = true;
    while (end > 0) {
      final start = max(end - buf.length, 0);
      await file.setPosition(start);
      final read = await file.readInto(buf, 0, end - start);
      for (var i = read - 1; i >= 0; i--) {
        if (buf[i] != _newline) {
          skipLast = false;
          continue;
        }
        if (skipLast) {
          skipLast = false;
          continue;
        }
        if (++newlines == lines) return start + i + 1;
      }
      end = start;
    }
    return 0;
  }
}

/// Facility to tail the contents of a file.
abstract class FileTailer {
  File get file;

  /// Starts to read from the file pointed at by this tailer.
  /// The caller of this function is responsible for cancelling the
  /// read request by calling the appropriate method if no more data
  /// shall be received.
  ///
  /// A tailer is streamed once; a second call throws a [StateError].
  Stream<List<int>> stream();

  /// Cancels the tailing once the given position at [pos] has been reached.
  /// Pass `-1` as [pos] to cancel immediately. A later call never puts off
  /// the stop an earlier one asked for.
  ///
  /// The returned future completes once reading has stopped.
  Future<void> cancel({int pos = -1});

  /// Creates a new tailer, that can be used to stream the contents of a file.
  ///
  /// [lines] and [bytes] say where to start, like `tail -n` and `tail -c`:
  /// `NUM` is the last NUM lines or bytes; `+NUM` starts at line NUM
  /// (counted from 1, as `tail` does) or at byte offset NUM (counted from 0,
  /// unlike `tail`). Without either the last ten lines are read. The file is not touched
  /// before [stream] is called, so it need not exist yet.
  ///
  /// With [follow] the tailer keeps reading what is appended to the file,
  /// looking for more every [readTimeout], until it is cancelled or the file is
  /// deleted.
  factory FileTailer(
    final File file, {
    final bool? follow,
    final String? lines,
    final String? bytes,
    final int? bufferSize,
    final Duration? readTimeout,
  }) {
    if (bufferSize != null && bufferSize < 1) {
      throw ArgumentError.value(bufferSize, 'bufferSize', 'must be positive');
    }
    // Zero would poll without a pause, at full speed.
    if (readTimeout != null && readTimeout <= Duration.zero) {
      throw ArgumentError.value(readTimeout, 'readTimeout', 'must be positive');
    }
    return _FileTailer(
      file,
      follow: follow ?? false,
      bufferSize: bufferSize ?? _defaultBufferSize,
      readTimeout: readTimeout ?? _defaultReadTimeout,
      start: _StartPosition.parse(lines: lines, bytes: bytes),
    );
  }

  /// Creates a new tailer that reads everything from the start of the given
  /// file.
  factory FileTailer.fromStart(
    final File file, {
    final bool? follow,
    final int? bufferSize,
    final Duration? readTimeout,
  }) => FileTailer(
    file,
    follow: follow,
    bufferSize: bufferSize,
    readTimeout: readTimeout,
    bytes: '+0',
  );
}

/// Default implementation of the file tailer interface.
///
/// It polls: at the end of the file it waits [_readTimeout] and reads again.
/// File system notifications are not used, because they are not reliable for
/// the game's journal (e.g. on network drives or under Proton on Linux, and
/// Windows reports appends late), and polling a file handle is cheap.
///
/// While the listener is paused nothing is read, so the file is never
/// buffered in memory; reading goes on the moment it resumes. A cancel wakes
/// the tailer at once, wherever it waits.
class _FileTailer implements FileTailer {
  _FileTailer(
    this.file, {
    required this._follow,
    required this._bufferSize,
    required this._readTimeout,
    required this._start,
  });

  @override
  final File file;
  final int _bufferSize;
  final Duration _readTimeout;
  final _StartPosition _start;
  final bool _follow;

  final Completer<void> _done = Completer();

  bool _streamed = false;
  bool _started = false;
  int _pos = 0;

  /// The offset to stop at, `-1` at once; `null` while not cancelled.
  int? _stopAt;

  /// Completed to end the current wait, see [_sleep].
  Completer<void>? _wake;

  @override
  Stream<List<int>> stream() {
    if (_streamed) throw StateError('A FileTailer is streamed only once.');
    _streamed = true;
    late final StreamController<List<int>> ctrl;
    ctrl = StreamController<List<int>>(
      onListen: () => unawaited(_run(ctrl)),
      onResume: _wakeUp,
      // A listener which goes away stops the reading, too.
      onCancel: () {
        _stop(-1);
        return _done.future;
      },
    );
    return ctrl.stream;
  }

  bool get _shouldStop {
    final stop = _stopAt;
    return stop != null && _pos >= stop;
  }

  /// Stops at [pos], or at once if it is negative; never later than a stop
  /// asked for before.
  void _stop(final int pos) {
    final before = _stopAt;
    _stopAt = pos < 0 || (before != null && before < 0)
        ? -1
        : before == null
        ? pos
        : min(before, pos);
    _wakeUp();
  }

  void _wakeUp() {
    final wake = _wake;
    _wake = null;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  /// Waits for [timeout], or without one until woken: by a resumed listener
  /// or a cancel. Not at all once the tailer is to stop: a cancel which came
  /// while it was reading found nobody to wake.
  Future<void> _sleep([final Duration? timeout]) async {
    if (_shouldStop) return;
    final wake = _wake = Completer<void>();
    final timer = timeout == null ? null : Timer(timeout, _wakeUp);
    try {
      await wake.future;
    } finally {
      timer?.cancel();
    }
  }

  Future<void> _run(final StreamController<List<int>> ctrl) async {
    _started = true;
    RandomAccessFile? handle;
    try {
      handle = await _open();
      if (handle == null) return;
      _pos = await _start.resolve(handle);
      await handle.setPosition(_pos);
      while (!_shouldStop) {
        // Hold back while the listener is paused, rather than buffering the
        // whole file in memory; it wakes the tailer when it resumes.
        if (ctrl.isPaused) {
          await _sleep();
          continue;
        }
        // A list of its own, of the length read: the one copy there is.
        final chunk = await handle.read(_bufferSize);
        if (chunk.isNotEmpty) {
          _pos += chunk.length;
          ctrl.add(chunk);
          continue;
        }
        // At the end of the file. A tailer cancelled at a position beyond it
        // waits for the rest to be written.
        if (!_follow) break;
        if (await handle.length() < _pos) {
          // The file was truncated or rewritten in place: start over.
          _pos = 0;
          await handle.setPosition(0);
          continue;
        }
        await _sleep(_readTimeout);
        if (_shouldStop || !await file.exists()) break;
      }
    } on Object catch (error, stackTrace) {
      if (!ctrl.isClosed) ctrl.addError(error, stackTrace);
    } finally {
      try {
        await handle?.close();
      } on FileSystemException {
        // Nothing is read from it any more.
      }
      // Completed before the stream is closed: closing waits for `onCancel`,
      // which waits for this.
      if (!_done.isCompleted) _done.complete();
      if (!ctrl.isClosed) unawaited(ctrl.close());
    }
  }

  /// Opens the file, waiting for it to be created while following; `null` if
  /// it does not exist and is not followed, or the tailer was cancelled.
  Future<RandomAccessFile?> _open() async {
    while (_stopAt == null) {
      try {
        // Opened right away, not after asking whether it exists: it may go
        // in between.
        return await file.open(mode: FileMode.read);
      } on FileSystemException {
        if (await file.exists()) rethrow;
        if (!_follow) return null;
      }
      await _sleep(_readTimeout);
    }
    return null;
  }

  @override
  Future<void> cancel({final int pos = -1}) {
    _stop(pos);
    if (!_started && !_done.isCompleted) _done.complete();
    // Wait until reading has truly come to an end.
    return _done.future;
  }
}
