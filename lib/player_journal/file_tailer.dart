import 'dart:async' show Completer, StreamController, unawaited;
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
    if (desc == null) {
      throw ArgumentError('Argument $mode must match format `[+]NUM`');
    }
    return _StartPosition(
      mode,
      desc.namedGroup('pfx') == '+',
      int.parse(desc.namedGroup('num')!),
    );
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
  /// Each call starts another read, so a tailer should be streamed only once.
  Stream<List<int>> stream();

  /// Cancels the tailing once the given position at [pos] has been reached.
  /// Pass `-1` as [pos] to cancel immediately.
  ///
  /// The returned future completes once reading has stopped.
  Future<void> cancel({int pos = -1});

  /// Creates a new tailer, that can be used to stream the contents of a file.
  ///
  /// [lines] and [bytes] say where to start, like `tail -n` and `tail -c`:
  /// `NUM` is the last NUM lines or bytes, `+NUM` starts at line or byte NUM.
  /// Without either the last ten lines are read. The file is not touched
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
  }) => _FileTailer(
    file,
    follow: follow ?? false,
    bufferSize: bufferSize ?? _defaultBufferSize,
    readTimeout: readTimeout ?? _defaultReadTimeout,
    start: _StartPosition.parse(lines: lines, bytes: bytes),
  );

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

/// Starts tailing the contents of a file.
(Stream<List<int>>, Future<void> Function({int pos})) tailFile(
  final File file, {
  final bool follow = false,
  final String? lines,
  final String? bytes,
  final int bufferSize = _defaultBufferSize,
  final Duration readTimeout = _defaultReadTimeout,
}) {
  final tailer = FileTailer(
    file,
    follow: follow,
    lines: lines,
    bytes: bytes,
    bufferSize: bufferSize,
    readTimeout: readTimeout,
  );
  return (tailer.stream(), tailer.cancel);
}

/// Default implementation of the file tailer interface.
///
/// It polls: at the end of the file it waits [_readTimeout] and reads again.
/// File system notifications are not used, because they are not reliable for
/// the game's journal (e.g. on network drives or under Proton on Linux, and
/// Windows reports appends late), and polling a file handle is cheap.
class _FileTailer implements FileTailer {
  final File _file;
  final Uint8List _buf;
  final Duration _readTimeout;
  final _StartPosition _start;
  final bool _follow;

  final Completer<void> _done = Completer();

  bool _started = false;
  int _pos = 0;
  bool _cancelled = false;
  int _cancelledPos = -1;

  _FileTailer(
    final File file, {
    required final bool follow,
    required final int bufferSize,
    required final Duration readTimeout,
    required final _StartPosition start,
  }) : _file = file,
       _buf = Uint8List(bufferSize),
       _readTimeout = readTimeout,
       _follow = follow,
       _start = start;

  @override
  File get file => _file;

  @override
  Stream<List<int>> stream() {
    late final StreamController<List<int>> ctrl;
    ctrl = StreamController<List<int>>(
      onListen: () => unawaited(_run(ctrl)),
      // A listener which goes away stops the reading, too.
      onCancel: () {
        _cancelled = true;
        _cancelledPos = -1;
        return _done.future;
      },
    );
    return ctrl.stream;
  }

  bool get _shouldStop => _cancelled && _pos >= _cancelledPos;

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
        // whole file in memory.
        if (ctrl.isPaused) {
          await Future<void>.delayed(_readTimeout);
          continue;
        }
        final length = await handle.length();
        if (length < _pos) {
          // The file was truncated or replaced in place: start over.
          _pos = 0;
          await handle.setPosition(0);
        }
        final read = await handle.readInto(_buf);
        if (read > 0) {
          _pos += read;
          ctrl.add(Uint8List.fromList(_buf.sublist(0, read)));
          continue;
        }
        // At the end of the file. A tailer cancelled at a position beyond it
        // waits for the rest to be written.
        if (!_follow) break;
        await Future<void>.delayed(_readTimeout);
        if (!await _file.exists()) break;
      }
    } on FileSystemException catch (error, stackTrace) {
      if (!ctrl.isClosed) ctrl.addError(error, stackTrace);
    } finally {
      await handle?.close();
      // Completed before the stream is closed: closing waits for `onCancel`,
      // which waits for this.
      if (!_done.isCompleted) _done.complete();
      if (!ctrl.isClosed) unawaited(ctrl.close());
    }
  }

  /// Opens the file, waiting for it to be created while following; `null` if
  /// it does not exist and is not followed, or the tailer was cancelled.
  Future<RandomAccessFile?> _open() async {
    while (!_cancelled) {
      if (await _file.exists()) {
        return _file.open(mode: FileMode.read);
      }
      if (!_follow) return null;
      await Future<void>.delayed(_readTimeout);
    }
    return null;
  }

  @override
  Future<void> cancel({final int pos = -1}) {
    _cancelled = true;
    _cancelledPos = pos;
    if (!_started && !_done.isCompleted) _done.complete();
    // Wait until reading has truly come to an end.
    return _done.future;
  }
}
