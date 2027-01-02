import 'dart:convert' show jsonDecode;
import 'package:edna/debug/app_log.dart' as app;
import 'dart:io' show Directory, File, FileSystemException;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:path/path.dart' as path;

import './companion_file.dart';
import './event_record/player_journal_event_record.dart';

/// Reads the companion files of the journal directory (`Market.json`,
/// `NavRoute.json`, ...) when the journal event announcing them arrives, and
/// keeps the latest content of each.
///
/// This is how EDDI does it: the game rewrites such a file right before it
/// writes the announcing event (see `JournalEventDefinition.companionFile`), so
/// the event is the moment to read it. Watching the files instead would see
/// half-written files and could not tell which event a file belongs to.
///
/// Two races are handled by comparing the `timestamp` of the file with the one
/// of the event:
///
/// * The event can be read before the file is completely written (the game
///   does not flush both together). While the file is older than the event,
///   unreadable or empty, it is read again a few times, see [retries].
/// * Replaying an old journal finds files written for later events. A file
///   newer than the event is not attached to it.
///
/// `Status.json` is not announced by events; it is watched by `PlayerJournal`.
class CompanionFiles {
  /// The journal directory the files are in.
  final Directory directory;

  /// How often a file is read again while it does not match its event yet.
  final int retries;

  /// How long to wait before reading a file again.
  final Duration retryDelay;

  /// Only events younger than this are waited for: older ones come from
  /// replaying a journal, and their files are long gone or overwritten.
  final Duration liveWindow;

  final DateTime Function() _clock;

  bool _disposed = false;

  /// When the content read last of a file was written. The game only ever
  /// replaces it by a later one, so older events need not look again.
  final Map<CompanionFile, DateTime> _written = {};

  final Map<CompanionFile, ValueNotifier<Map<String, dynamic>?>> _latest = {
    for (final file in CompanionFile.values) file: ValueNotifier(null),
  };

  CompanionFiles(
    this.directory, {
    this.retries = 10,
    this.retryDelay = const Duration(milliseconds: 100),
    this.liveWindow = const Duration(seconds: 30),
    final DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// The companion file [record] announces, `null` if none.
  ///
  /// `Cargo` is an exception: at startup and for the SRV the game writes the
  /// whole hold into the event (`Inventory`), and only otherwise into
  /// `Cargo.json`.
  static CompanionFile? announcedBy(final PlayerJournalEventRecord record) {
    final file = record.definition?.companionFile;
    if (file == CompanionFile.cargo && record.rawJson['Inventory'] is List) {
      return null;
    }
    return file;
  }

  /// The content of [file] last attached to an event, `null` until then.
  Map<String, dynamic>? latest(final CompanionFile file) =>
      _latest[file]!.value;

  /// Notifies whenever new content of [file] was attached to an event.
  ValueListenable<Map<String, dynamic>?> listenable(final CompanionFile file) =>
      _latest[file]!;

  /// Reads [file] now, `null` if it is missing, empty or not a JSON object
  /// (e.g. half written).
  Future<Map<String, dynamic>?> read(final CompanionFile file) async {
    final handle = File(path.join(directory.path, file.fileName));
    try {
      final content = (await handle.readAsString()).trim();
      if (content.isEmpty) return null;
      final json = jsonDecode(content);
      return json is Map<String, dynamic> ? json : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Reads the companion file [record] announces and attaches its content as
  /// `record.companion`, see the class description. Returns whether something
  /// was attached; never throws.
  Future<bool> attach(final PlayerJournalEventRecord record) async {
    final file = announcedBy(record);
    if (file == null) return false;
    final live = _clock().toUtc().difference(record.timestamp) < liveWindow;
    if (!live && (_written[file]?.isAfter(record.timestamp) ?? false)) {
      return false;
    }
    final attempts = live ? retries + 1 : 1;
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (attempt > 0) await Future<void>.delayed(retryDelay);
      final json = await read(file);
      if (json == null) continue;
      final written = DateTime.tryParse(json['timestamp']?.toString() ?? '');
      if (written != null) _written[file] = written;
      if (written == null || written.isAtSameMomentAs(record.timestamp)) {
        record.companion = json;
        if (!_disposed) _latest[file]!.value = json;
        return true;
      }
      if (written.isAfter(record.timestamp)) {
        // Written for a later event: this one is replayed from the past.
        return false;
      }
    }
    if (live) {
      app.log(
        '${file.fileName} did not match the ${record.event} event of '
        '${record.timestamp}; nothing attached.',
        name: 'CompanionFiles',
      );
    }
    return false;
  }

  /// Releases the listeners of [listenable].
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final notifier in _latest.values) {
      notifier.dispose();
    }
  }
}
