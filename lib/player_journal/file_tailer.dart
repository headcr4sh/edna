import 'dart:async' show Completer, StreamController, Timer, unawaited;
import 'dart:io' show File, FileMode, FileSystemException, RandomAccessFile;
import 'dart:math' show min;

/// As much as `File.openRead` reads at once. Every read is a round trip to
/// the I/O thread, which costs about as much as copying 64 KiB does: smaller
/// blocks spend most of their time on that, larger ones gain little and are
/// allocated in full for every look at the end of the file.
const _bufferSize = 64 * 1024;

/// Follows a file: streams what it holds and then what is appended to it.
///
/// It polls: at the end of the file it waits and reads again. File system
/// notifications are not used, because they are not reliable for the game's
/// journal (e.g. on network drives or under Proton on Linux, and Windows
/// reports appends late), and polling a file handle is cheap.
///
/// While the listener is paused nothing is read, so the file is never
/// buffered in memory; reading goes on the moment it resumes. A cancel wakes
/// the tailer at once, wherever it waits.
class FileTailer {
  /// Creates a tailer which reads [file] from the byte offset [from] - from
  /// its end, if it is shorter - and keeps reading what is appended to it,
  /// looking for more every [readTimeout], until it is cancelled or the file
  /// is deleted.
  ///
  /// The file is not touched before [stream] is called and need not exist
  /// yet: the tailer waits for it.
  FileTailer(
    this._file, {
    final int from = 0,
    this._readTimeout = const Duration(milliseconds: 100),
  }) : _pos = from {
    if (from < 0) {
      throw ArgumentError.value(from, 'from', 'must not be negative');
    }
    // Zero would poll without a pause, at full speed.
    if (_readTimeout <= Duration.zero) {
      throw ArgumentError.value(
        _readTimeout,
        'readTimeout',
        'must be positive',
      );
    }
  }

  final File _file;
  final Duration _readTimeout;

  final Completer<void> _done = Completer();

  bool _streamed = false;
  bool _started = false;
  int _pos;

  /// The offset to stop at, `-1` at once; `null` while not cancelled.
  int? _stopAt;

  /// Completed to end the current wait, see [_sleep].
  Completer<void>? _wake;

  /// Starts to read from the file pointed at by this tailer.
  /// The caller of this function is responsible for cancelling the
  /// read request by calling the appropriate method if no more data
  /// shall be received.
  ///
  /// A tailer is streamed once; a second call throws a [StateError].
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

  /// Cancels the tailing once the given position at [pos] has been reached.
  /// Pass `-1` as [pos] to cancel immediately. A later call never puts off
  /// the stop an earlier one asked for.
  ///
  /// The returned future completes once reading has stopped.
  Future<void> cancel({final int pos = -1}) {
    _stop(pos);
    if (!_started && !_done.isCompleted) _done.complete();
    // Wait until reading has truly come to an end.
    return _done.future;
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
      _pos = min(_pos, await handle.length());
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
        if (await handle.length() < _pos) {
          // The file was truncated or rewritten in place: start over.
          _pos = 0;
          await handle.setPosition(0);
          continue;
        }
        await _sleep(_readTimeout);
        if (_shouldStop || !await _file.exists()) break;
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

  /// Opens the file, waiting for it to be created; `null` if the tailer was
  /// cancelled before there was one.
  Future<RandomAccessFile?> _open() async {
    while (_stopAt == null) {
      try {
        // Opened right away, not after asking whether it exists: it may go
        // in between.
        return await _file.open(mode: FileMode.read);
      } on FileSystemException {
        if (await _file.exists()) rethrow;
      }
      await _sleep(_readTimeout);
    }
    return null;
  }
}
