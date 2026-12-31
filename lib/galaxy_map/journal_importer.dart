import 'dart:convert' show jsonDecode;

import 'package:edna/galaxy_map/galaxy_service.dart' show GalaxyService;
import 'package:edna/galaxy_map/visited_systems.dart' show VisitedSystems;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/startup_screen.dart' show showJournalImport;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show BuildContext;

/// The version of the journal importer, from
/// `assets/journal-importer.json`: raised whenever it learns to collect
/// something new from old journals. `galaxy.db` keeps the version which
/// read the journals up to its position (`journal_read.importer_version`);
/// a lower one makes the next import read every journal again, see
/// `VisitedSystems.importerVersion`. 0 if the asset cannot be read: then
/// nothing is read again.
Future<int> loadJournalImporterVersion() async {
  try {
    final json = jsonDecode(
      await rootBundle.loadString('assets/journal-importer.json'),
    );
    return json is Map && json['version'] is int ? json['version'] as int : 0;
  } on Object {
    return 0;
  }
}

/// Reads every journal again, as Preferences > General asks, showing what
/// the start shows while it imports them.
Future<void> readJournalsAgain(final BuildContext context) async {
  final directory = PlayerJournal.localJournalPath();
  if (directory == null) return;
  await showJournalImport(
    context,
    (onBytes) => VisitedSystems.instance.readJournalsAgain(
      directory,
      onBytes: onBytes,
      // The friends list is kept apart from galaxy.db: the journals tell
      // it, too.
      onFriends: SessionStorage().hostilePart.takeOldFriends,
    ),
  );
  // What the map shows, with what was appended meanwhile.
  GalaxyService.instance.importNow();
}

/// When every journal was last read from the first one to the newest.
Future<DateTime?> lastFullJournalRead() =>
    VisitedSystems.instance.lastFullRead();
