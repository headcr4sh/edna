import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show jsonDecode;
import 'package:edna/debug/app_log.dart' as app;
import 'dart:io'
    show File, FileSystemEvent, FileSystemModifyEvent, FileSystemMoveEvent;

import 'package:async/async.dart' show StreamGroup;
import 'package:flutter/foundation.dart' show ChangeNotifier, visibleForTesting;

/// A JSON file the game rewrites now and then - `Status.json` - and what it
/// last said, as [model].
///
/// The game rewrites the file in place: whoever reads at the wrong moment
/// finds it empty or half written. Such a read is no news - [model] keeps
/// what the file said before, and the file is read again a moment later.
/// Only a file which is gone takes the model away. Listeners hear of
/// changes of the content only.
class JsonFile<M> with ChangeNotifier {
  JsonFile({required this._file, required this._decoder}) {
    // Initial event, because the file might already contain data which
    // we want to consume before the file is being replaced.
    final initialEvent = FileSystemModifyEvent(_file.path, false, true);
    final events = StreamGroup.merge([
      Stream.value(initialEvent),
      // The directory is watched, not the file: the file may not exist yet, and
      // a watch on a missing file does not report its creation.
      _file.parent.watch(events: FileSystemEvent.all),
    ]);
    app.log('Watching file: "${_file.path}"', name: 'JsonFile');
    _subscription = events.listen((final data) {
      // Whatever happened to the file - written, created, deleted, moved -
      // what it says now is read.
      if (data.path == _file.path ||
          (data is FileSystemMoveEvent && data.destination == _file.path)) {
        _read();
      }
    }, onError: (final Object error) => app.log('$error', name: 'JsonFile'));
  }

  /// How long after a read of a half written file it is read again.
  @visibleForTesting
  static Duration retryDelay = const Duration(milliseconds: 50);

  /// How often in a row a half written file is read again.
  static const int maxRetries = 5;

  final File _file;
  final M Function(Map<String, dynamic>) _decoder;
  late final StreamSubscription<FileSystemEvent> _subscription;

  M? _model;
  String? _content;
  Timer? _retry;
  int _retries = 0;

  M? get model => _model;

  void _read() {
    _retry?.cancel();
    _retry = null;
    final String content;
    try {
      if (!_file.existsSync()) {
        _retries = 0;
        _set(null, null);
        return;
      }
      content = _file.readAsStringSync().trim();
    } on Object catch (error) {
      // Held open by the game (Windows), or gone meanwhile: try again.
      app.log('Cannot read ${_file.path}: $error', name: 'JsonFile');
      _again();
      return;
    }
    if (content == _content) {
      _retries = 0;
      return;
    }
    if (content.isEmpty) {
      _again();
      return;
    }
    try {
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) {
        _again();
        return;
      }
      _retries = 0;
      _set(_decoder(decoded), content);
    } on FormatException {
      // Half written.
      _again();
    } on Object catch (error) {
      // Complete JSON of an unexpected shape: keep what was known.
      _retries = 0;
      app.log('Cannot decode ${_file.path}: $error', name: 'JsonFile');
    }
  }

  void _again() {
    if (_retries >= maxRetries) {
      _retries = 0;
      return;
    }
    _retries++;
    _retry = Timer(retryDelay, _read);
  }

  void _set(final M? model, final String? content) {
    if (content == _content && (model == null) == (_model == null)) return;
    _model = model;
    _content = content;
    notifyListeners();
  }

  void close() {
    _retry?.cancel();
    unawaited(_subscription.cancel());
    _model = null;
    _content = null;
  }

  @override
  String toString() => _file.absolute.path;
}
