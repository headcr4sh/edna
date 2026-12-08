import 'dart:async';
import 'dart:io' show Directory;

import 'package:edna/edsm/edsm_throttle.dart' show EdsmThrottle;
import 'package:edna/network/response_cache.dart' show mobileDataDirectory;
import 'package:flutter_test/flutter_test.dart' show setUp;

/// Runs before the tests of every file: the files E.D.N.A. keeps for itself
/// (caches, visited systems, see `ednaDataFile`) go to a directory of the test
/// run instead of the one of the player, so that no test leaves fake answers
/// behind in the caches of the real app.
Future<void> testExecutable(final FutureOr<void> Function() testMain) async {
  final dir = Directory.systemTemp.createTempSync('edna_test_data');
  mobileDataDirectory = dir.path;
  // Tests talk to fakes of EDSM: no pause between requests, and no 429 of
  // one test holds up the next.
  EdsmThrottle.minGap = Duration.zero;
  setUp(EdsmThrottle.instance.reset);
  try {
    await testMain();
  } finally {
    try {
      dir.deleteSync(recursive: true);
    } on Object {
      // Still open somewhere; the system cleans its temporary directory.
    }
  }
}
