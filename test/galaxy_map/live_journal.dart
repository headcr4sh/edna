import 'dart:io' show File;

import 'package:edna/data/reported_blocks.dart' show JournalState;

/// A session which has read [file] up to its end, and has nothing to save.
JournalState readTo(final File file) =>
    JournalState(position: (path: file.path, end: file.lengthSync()));
