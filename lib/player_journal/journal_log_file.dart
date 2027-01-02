import 'dart:convert' show Utf8Decoder;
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

/// A complete line of a journal: the bytes of [data] from [start] to [stop].
class JournalLine {
  const JournalLine._(this.data, this.start, this.stop, this.end);

  final Uint8List data;
  final int start;
  final int stop;

  /// The offset in the file after the line and its newline: where the importer
  /// goes on, see `JournalState`.
  final int end;

  /// Decoded only when asked for: the importer skips most lines by their bytes.
  String get text =>
      const Utf8Decoder(allowMalformed: true).convert(data, start, stop);
}

/// Splits the blocks read from a journal into lines, for the session and the
/// importer alike. A last line without a newline is not complete: it waits for
/// the next block, and does not count as read.
class JournalLineSplitter {
  /// For blocks read from the byte offset [from] on.
  JournalLineSplitter([final int from = 0]) : _end = from;

  final _partial = BytesBuilder(copy: false);
  int _end;

  /// The offset after the last complete line.
  int get end => _end;

  /// The offset after the last block, with the line which is not complete.
  int get position => _end + _partial.length;

  /// The lines, but for empty ones, which [block] completes.
  List<JournalLine> add(final List<int> block) {
    final split = block.lastIndexOf(0x0a) + 1;
    if (split == 0) {
      _partial.add(block);
      return const [];
    }
    // A line can span blocks, and so can a UTF-8 character or a CRLF.
    _partial.add(split == block.length ? block : block.sublist(0, split));
    final data = _partial.takeBytes();
    if (split < block.length) _partial.add(block.sublist(split));
    final lines = <JournalLine>[];
    var start = 0;
    for (var i = 0; i < data.length; i++) {
      if (data[i] != 0x0a && data[i] != 0x0d) continue;
      final stop = i;
      // The data ends with a newline: there is a byte after a CR.
      if (data[i] == 0x0d && data[i + 1] == 0x0a) i++;
      if (stop > start) {
        lines.add(JournalLine._(data, start, stop, _end + i + 1));
      }
      start = i + 1;
    }
    _end += data.length;
    return lines;
  }
}
