import 'dart:io' show File;

import 'package:edna/player_journal/journal_state.dart' show JournalState;

/// A session which has read [file] up to its end.
JournalState readTo(final File file) =>
    JournalState(position: (path: file.path, end: file.lengthSync()));
