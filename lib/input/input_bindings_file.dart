import 'package:edna/host_environment.dart' show HostEnvironment;
import 'dart:io' show Directory, File, Platform;

import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as path;

/// The `Options` directory (key bindings, graphics settings) of the game the
/// journal in [journal] belongs to, `null` if there is none to be found.
///
/// Below the directory of the user, the game keeps its journal in
/// `Saved Games/Frontier Developments/Elite Dangerous` and its options in
/// `AppData/Local/Frontier Developments/Elite Dangerous/Options` - on Windows
/// and in the Proton prefix of any Steam library alike. So a journal directory set in
/// the preferences, or found in another Steam library, leads to its options.
@visibleForTesting
String? optionsNextToJournal(final Directory? journal) {
  if (journal == null) return null;
  final parts = path.split(path.normalize(journal.absolute.path));
  if (parts.length < 4) return null;
  final tail = [
    for (final p in parts.sublist(parts.length - 3)) p.toLowerCase(),
  ];
  if (tail[0] != 'saved games' ||
      tail[1] != 'frontier developments' ||
      tail[2] != 'elite dangerous') {
    return null;
  }
  final options = path.joinAll([
    ...parts.sublist(0, parts.length - 3),
    'AppData',
    'Local',
    'Frontier Developments',
    'Elite Dangerous',
    'Options',
  ]);
  return Directory(options).existsSync() ? options : null;
}

/// The custom key bindings of the game: next to the journal E.D.N.A. reads
/// (see [optionsNextToJournal]), else where a default installation keeps
/// them.
File inputBindingsCustomFile() {
  final options = optionsNextToJournal(PlayerJournal.journalDirectory());
  if (options != null) {
    return File(path.join(options, 'Bindings', 'Custom.4.2.binds'));
  }
  final String edCustomBindingsPath;
  if (Platform.isWindows) {
    final userHomePath = HostEnvironment.variables()['USERPROFILE'];
    if (userHomePath == null || userHomePath.isEmpty) {
      throw Exception('Variable %USERPROFILE% has not been set');
    }
    edCustomBindingsPath = path.join(
      userHomePath,
      'AppData',
      'Local',
      'Frontier Developments',
      'Elite Dangerous',
      'Options',
      'Bindings',
      'Custom.4.2.binds',
    );
  } else if (Platform.isLinux) {
    final userHomePath = HostEnvironment.variables()['HOME'];
    if (userHomePath == null || userHomePath.isEmpty) {
      throw Exception('Variable \$HOME has not been set');
    }
    edCustomBindingsPath = path.joinAll([
      userHomePath,
      '.local',
      'share',
      'Steam',
      'steamapps',
      'compatdata',
      '359320',
      'pfx',
      'drive_c',
      'users',
      'steamuser',
      'AppData',
      'Local',
      'Frontier Developments',
      'Elite Dangerous',
      'Options',
      'Bindings',
      'Custom.4.2.binds',
    ]);
  } else {
    throw Exception('Custom input binding configuration not found');
  }
  return File(edCustomBindingsPath);
}
