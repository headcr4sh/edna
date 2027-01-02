import 'dart:io' show File;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:edna/player_journal/file_tailer.dart' show FileTailer;
import 'package:edna/player_journal/journal_log_file.dart'
    show JournalLine, JournalLineSplitter;

/// Reads one journal log file, for the importer and the session alike: [read]
/// gives what is in the file, [watch] goes on from there with what the game
/// appends. Each byte is read once.
///
/// The lines come in the blocks they were read in. An incomplete last line
/// waits for its rest.
class JournalReader {
  /// Reads [file] from the byte offset [from], where a line has to begin.
  JournalReader(
    this.file, {
    final int from = 0,
    this.pollInterval = const Duration(milliseconds: 250),
  }) : _splitter = JournalLineSplitter(from);

  final File file;

  /// How long [watch] waits at the end of the file before it reads again.
  final Duration pollInterval;

  final JournalLineSplitter _splitter;
  FileTailer? _tailer;

  /// The offset after the last complete line.
  int get end => _splitter.end;

  /// How much of the file is read, with a line which is not complete.
  int get position => _splitter.position;

  /// What is in the file now, or up to the offset [until].
  Stream<List<JournalLine>> read({final int? until}) =>
      file.openRead(position, until).map(_split);

  /// What is in the file after [position] and what is appended to it, until
  /// [stop] is called or the file is deleted.
  Stream<List<JournalLine>> watch() => (_tailer = FileTailer(
    file,
    from: position,
    readTimeout: pollInterval,
  )).stream().map(_split);

  List<JournalLine> _split(final List<int> block) {
    debugOnRead?.call(file, block.length);
    return _splitter.add(block);
  }

  /// Told of every block which is read, by whatever reader.
  @visibleForTesting
  static void Function(File file, int bytes)? debugOnRead;

  /// Ends [watch], at once or when the offset [at] is reached.
  Future<void> stop({final int at = -1}) async => _tailer?.cancel(pos: at);
}
