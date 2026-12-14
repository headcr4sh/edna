import 'dart:io';

import 'package:edna/debug/log_store.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:edna/version.dart' show ednaBuildNumber, ednaVersion;
import 'package:path/path.dart' show join;

/// Everything E.D.N.A. logs while it starts, as plain text in `startup.log`
/// beside its other files (`%LOCALAPPDATA%\edna` on Windows), or in the
/// temporary directory if that cannot be written. It is written line by line
/// from the first line of `main` on, so that a start which fails or hangs
/// before the window shows anything can still be looked into: the log
/// database only takes entries once it is open, and the debug page only
/// shows them once the app runs.
///
/// Each start writes it anew. It ends once the app has drawn its first frame,
/// see [end], and never grows beyond [maxBytes].
class StartupLog {
  StartupLog._(this.file, this._out);

  static const int maxBytes = 1024 * 1024;

  /// The log of this start, `null` before [begin] and after [end] - or if no
  /// file could be written.
  static StartupLog? current;

  /// Where the log of this start is written.
  final File file;
  final RandomAccessFile _out;
  int _written = 0;

  /// Starts the log of this start, and has it hear of every entry of the app
  /// log from now on, see `LogStore.mirror`.
  static StartupLog? begin(final List<String> args) {
    for (final candidate in [
      () => ednaDataFile('startup.log'),
      () => File(join(Directory.systemTemp.path, 'edna-startup.log')),
    ]) {
      try {
        final file = candidate();
        file.parent.createSync(recursive: true);
        final log = StartupLog._(file, file.openSync(mode: FileMode.write));
        current = log;
        log.write(
          'E.D.N.A. $ednaVersion (build ${ednaBuildNumber ?? '-'}) starting '
          'at ${DateTime.now().toIso8601String()}\n'
          'System: ${Platform.operatingSystem} '
          '${Platform.operatingSystemVersion}, '
          '${Platform.numberOfProcessors} processors, '
          'locale ${Platform.localeName}\n'
          'Dart: ${Platform.version}\n'
          'Executable: ${Platform.resolvedExecutable}\n'
          'Arguments: ${args.join(' ')}\n\n',
        );
        LogStore.instance.mirror = log.add;
        return log;
      } on Object {
        // The next place, or none.
      }
    }
    return null;
  }

  /// Writes [entry] at once: a start which dies right after keeps it.
  void add(final LogEntry entry) {
    final detail = entry.detail;
    write(
      '${entry.at.toIso8601String()} ${entry.level.name.toUpperCase()} '
      '${entry.message}\n'
      '${detail == null || detail.isEmpty ? '' : '$detail\n'}',
    );
  }

  void write(final String text) {
    if (_written > maxBytes) return;
    try {
      _out.writeStringSync(text);
      _out.flushSync();
      _written += text.length;
      if (_written > maxBytes) {
        _out.writeStringSync('\n[The startup log is full.]\n');
      }
    } on Object {
      // A log which cannot be written is no reason to fail.
    }
  }

  /// Ends the log: the app has started, the app log takes over.
  void end(final String note) {
    if (LogStore.instance.mirror == add) LogStore.instance.mirror = null;
    write('${DateTime.now().toIso8601String()} $note\n');
    try {
      _out.closeSync();
    } on Object {
      // Closed already.
    }
    if (identical(current, this)) current = null;
  }
}
