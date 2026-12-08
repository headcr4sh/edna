import 'dart:io' show Directory, File, FileSystemException;

import 'package:path/path.dart' as path;

/// The Steam app id of Elite Dangerous.
const String eliteSteamAppId = '359320';

/// Where Steam may live below the home directory on Linux: the native
/// package (both links and the real directory), Flatpak and Snap.
List<String> steamRoots(final String home) => [
  path.join(home, '.steam', 'steam'),
  path.join(home, '.steam', 'root'),
  path.join(home, '.local', 'share', 'Steam'),
  path.join(
    home,
    '.var',
    'app',
    'com.valvesoftware.Steam',
    '.local',
    'share',
    'Steam',
  ),
  path.join(home, 'snap', 'steam', 'common', '.local', 'share', 'Steam'),
];

/// The journal directory of the game in the Proton prefix of a Steam library.
String journalInLibrary(final String library) => path.joinAll([
  library,
  'steamapps',
  'compatdata',
  eliteSteamAppId,
  'pfx',
  'drive_c',
  'users',
  'steamuser',
  'Saved Games',
  'Frontier Developments',
  'Elite Dangerous',
]);

/// Reads Valve's KeyValues text format (`libraryfolders.vdf`) into nested
/// maps; `null` if [text] is not that format.
Map<String, Object?>? parseVdf(final String text) {
  var i = 0;
  String? token() {
    while (i < text.length) {
      final c = text[i];
      if (c == '/' && i + 1 < text.length && text[i + 1] == '/') {
        while (i < text.length && text[i] != '\n') {
          i++;
        }
      } else if (c.trim().isEmpty) {
        i++;
      } else {
        break;
      }
    }
    if (i >= text.length) return null;
    final c = text[i];
    if (c == '{' || c == '}') {
      i++;
      return c;
    }
    final out = StringBuffer();
    if (c == '"') {
      i++;
      while (i < text.length && text[i] != '"') {
        if (text[i] == r'\' && i + 1 < text.length) i++;
        out.write(text[i]);
        i++;
      }
      i++;
      // A quoted token is never a brace: mark it so.
      return '"$out';
    }
    while (i < text.length && text[i].trim().isNotEmpty && text[i] != '{') {
      out.write(text[i]);
      i++;
    }
    return '"$out';
  }

  Map<String, Object?>? block({final bool nested = false}) {
    final map = <String, Object?>{};
    while (true) {
      final key = token();
      if (key == null) return nested ? null : map;
      if (key == '}') return nested ? map : null;
      if (key == '{') return null;
      final value = token();
      if (value == null || value == '}') return null;
      if (value == '{') {
        final inner = block(nested: true);
        if (inner == null) return null;
        map[key.substring(1)] = inner;
      } else {
        map[key.substring(1)] = value.substring(1);
      }
    }
  }

  final result = block();
  return result == null || result.isEmpty ? null : result;
}

/// The Steam libraries `libraryfolders.vdf` lists, those holding Elite
/// Dangerous first. Knows the format with `path` and `apps` per library and
/// the old one with paths as values.
List<({String path, bool hasElite})> librariesOf(final String vdf) {
  final parsed = parseVdf(vdf);
  final root = parsed?.values.whereType<Map<String, Object?>>().firstOrNull;
  if (root == null) return const [];
  final libraries = <({String path, bool hasElite})>[];
  for (final MapEntry(:key, :value) in root.entries) {
    if (int.tryParse(key) == null) continue;
    if (value is String) {
      libraries.add((path: value, hasElite: false));
    } else if (value is Map && value['path'] is String) {
      final apps = value['apps'];
      libraries.add((
        path: value['path'] as String,
        hasElite: apps is Map && apps.containsKey(eliteSteamAppId),
      ));
    }
  }
  libraries.sort((a, b) => (b.hasElite ? 1 : 0).compareTo(a.hasElite ? 1 : 0));
  return libraries;
}

/// The journal directory of a Steam installation of the game on Linux, found
/// in the configuration of Steam below [home]: the library Steam installed
/// the game into, or one with an app manifest or journal of it. `null` if
/// Steam or the game cannot be found.
Directory? findSteamJournal(final String home) {
  final installed = <String>[];
  final others = <String>[];
  final seen = <String>{};
  for (final root in steamRoots(home)) {
    for (final file in [
      path.join(root, 'steamapps', 'libraryfolders.vdf'),
      path.join(root, 'config', 'libraryfolders.vdf'),
    ]) {
      final String text;
      try {
        text = File(file).readAsStringSync();
      } on FileSystemException {
        continue;
      }
      final libraries = librariesOf(text);
      // The old format does not list the Steam directory itself.
      final all = [
        ...libraries,
        if (!libraries.any((l) => path.equals(l.path, root)))
          (path: root, hasElite: false),
      ];
      for (final library in all) {
        if (!seen.add(_resolve(library.path))) continue;
        final hasElite =
            library.hasElite ||
            File(
              path.join(
                library.path,
                'steamapps',
                'appmanifest_$eliteSteamAppId.acf',
              ),
            ).existsSync();
        (hasElite ? installed : others).add(library.path);
      }
    }
  }
  // The first where the game left a journal, where it is installed first;
  // else where it is installed, the journal to come.
  for (final library in [...installed, ...others]) {
    final journal = Directory(journalInLibrary(library));
    if (journal.existsSync()) return journal;
  }
  return installed.isEmpty
      ? null
      : Directory(journalInLibrary(installed.first));
}

String _resolve(final String p) {
  try {
    return Directory(p).resolveSymbolicLinksSync();
  } on FileSystemException {
    return path.normalize(p);
  }
}
