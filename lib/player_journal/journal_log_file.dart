import 'dart:async' show StreamTransformer;
import 'dart:convert' show LineSplitter, Utf8Decoder;
import 'dart:io';
import 'dart:typed_data' show BytesBuilder, Uint8List;
import 'package:path/path.dart' as path;

/// Regular expression to match the format of Journal files as we know them.
///
/// The game has used two formats for the date stamp, both in local time:
/// `Journal.YYMMDDHHMMSS.NN.log` in older versions and
/// `Journal.YYYY-MM-DDTHHMMSS.NN.log` in current ones. A journal directory
/// kept over the years holds both. `NN` is the part, which counts up
/// when a session continues in another file.
RegExp journalFilePattern = RegExp(
  r'^Journal\.(?<datestamp>\d{12}|\d{4}-\d{2}-\d{2}T\d{6})\.(?<part>\d+)\.log$',
);

/// The name of a journal log file, ordered by when the game started it.
///
/// The two formats of the date stamp cannot be compared as text (`210101...`
/// would sort after `2022-01-01...`), so they are parsed into a point in time.
class JournalLogFileName implements Comparable<JournalLogFileName> {
  final File file;

  /// When the game started the file, in the local time of the machine the
  /// game runs on - which is all we need for ordering.
  final DateTime started;
  final int part;

  const JournalLogFileName._(this.file, this.started, this.part);

  /// The name of [file], `null` if it is not a journal log file.
  static JournalLogFileName? of(final File file) {
    final match = journalFilePattern.firstMatch(path.basename(file.path));
    if (match == null) return null;
    final stamp = match.namedGroup('datestamp')!;
    final digits = stamp.replaceAll(RegExp(r'[-T]'), '');
    // The old format has a two-digit year; the game is younger than 2000.
    final year = digits.length == 12
        ? 2000 + int.parse(digits.substring(0, 2))
        : int.parse(digits.substring(0, 4));
    final rest = digits.substring(digits.length - 10);
    int at(final int i) => int.parse(rest.substring(i, i + 2));
    final started = DateTime.utc(year, at(0), at(2), at(4), at(6), at(8));
    return JournalLogFileName._(
      file,
      started,
      int.parse(match.namedGroup('part')!),
    );
  }

  @override
  int compareTo(final JournalLogFileName other) {
    final byTime = started.compareTo(other.started);
    if (byTime != 0) return byTime;
    final byPart = part.compareTo(other.part);
    return byPart != 0 ? byPart : toString().compareTo(other.toString());
  }

  bool isNewerThan(final JournalLogFileName other) => compareTo(other) > 0;

  @override
  String toString() => path.basename(file.path);
}

/// All journal log files in [playerJournalPath], oldest first; empty while
/// the directory does not exist.
Future<List<JournalLogFileName>> journalLogFiles({
  required Directory playerJournalPath,
}) async {
  if (!await playerJournalPath.exists()) {
    return const [];
  }
  final files = <JournalLogFileName>[];
  try {
    await for (final entity in playerJournalPath.list()) {
      if (entity is! File) continue;
      final name = JournalLogFileName.of(entity);
      if (name != null) files.add(name);
    }
  } on FileSystemException {
    // The directory went away while it was listed.
  }
  files.sort();
  return files;
}

/// The newest journal log file in [playerJournalPath], `null` while there is
/// none - which includes a directory the game has not created yet.
Future<File?> currentJournalLogFile({
  required Directory playerJournalPath,
}) async {
  final files = await journalLogFiles(playerJournalPath: playerJournalPath);
  return files.isEmpty ? null : files.last.file;
}

/// The newest journal log file in [playerJournalPath] if it is newer than
/// [currentJournalFile], `null` otherwise.
///
/// A file is newer when the game started it later, see [JournalLogFileName],
/// not merely when its name differs: old journals copied into the directory
/// must not be taken for a new session.
Future<File?> nextJournalLogFile({
  required Directory playerJournalPath,
  required File currentJournalFile,
}) async {
  final files = await journalLogFiles(playerJournalPath: playerJournalPath);
  if (files.isEmpty) return null;
  final newest = files.last;
  final current = JournalLogFileName.of(currentJournalFile);
  if (current == null) {
    return newest.file.path != currentJournalFile.path ? newest.file : null;
  }
  return newest.isNewerThan(current) ? newest.file : null;
}

/// Where the last complete line of [file] ends: a line the game is still
/// writing is left for later.
Future<int> endOfLastLine(final File file) async {
  RandomAccessFile? handle;
  try {
    handle = await file.open();
    var end = await handle.length();
    final buf = Uint8List(8192);
    while (end > 0) {
      final start = end > buf.length ? end - buf.length : 0;
      await handle.setPosition(start);
      final read = await handle.readInto(buf, 0, end - start);
      for (var i = read - 1; i >= 0; i--) {
        if (buf[i] == 0x0A) return start + i + 1;
      }
      end = start;
    }
    return 0;
  } finally {
    await handle?.close();
  }
}

/// The lines of a file read from the byte offset [from], each with the offset
/// after its newline: where the importer goes on, see `JournalState`. A last
/// line without a newline is not complete, and does not count as read.
StreamTransformer<List<int>, (String, int)> journalLines([final int from = 0]) {
  const decoder = Utf8Decoder(allowMalformed: true);
  final partial = BytesBuilder(copy: false);
  var end = from;
  return StreamTransformer.fromHandlers(
    handleData: (final block, final sink) {
      var start = 0;
      while (true) {
        final next = block.indexOf(0x0A, start) + 1;
        if (next == 0) break;
        partial.add(block.sublist(start, next));
        start = next;
        end += partial.length;
        for (final line in LineSplitter.split(
          decoder.convert(partial.takeBytes()),
        )) {
          sink.add((line, end));
        }
      }
      if (start < block.length) partial.add(block.sublist(start));
    },
    handleDone: (final sink) {
      for (final line in LineSplitter.split(
        decoder.convert(partial.takeBytes()),
      )) {
        sink.add((line, end));
      }
      sink.close();
    },
  );
}
