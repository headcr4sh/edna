import 'dart:io' show Directory, File, Platform, Process;

/// The executable of Elite Dangerous (Horizons and Odyssey alike); under
/// Proton it is the same Windows executable.
const String eliteExecutable = 'EliteDangerous64.exe';

/// Whether the game runs on this machine: `true` or `false` where the
/// processes can be looked at (Linux, Windows), `null` where they cannot or
/// the look failed.
Future<bool?> isGameProcessRunning() async {
  try {
    if (Platform.isLinux) {
      // A Flatpak sandbox sees its own processes only: the game is never
      // among them, which says nothing about whether it runs.
      if (inFlatpak()) return null;
      return await _linux(Directory('/proc'));
    }
    if (Platform.isWindows) {
      final result = await Process.run('tasklist', [
        '/FI',
        'IMAGENAME eq $eliteExecutable',
        '/NH',
      ]);
      if (result.exitCode != 0) return null;
      return '${result.stdout}'.toLowerCase().contains(
        eliteExecutable.toLowerCase(),
      );
    }
  } on Object {
    return null;
  }
  return null;
}

/// Whether this process runs in a Flatpak sandbox, which marks itself with
/// [info]; public for tests.
bool inFlatpak([final String info = '/.flatpak-info']) =>
    File(info).existsSync();

/// Looks through the command lines of the processes in [proc]; public for
/// tests, which give a directory of their own.
Future<bool?> gameProcessIn(final Directory proc) => _linux(proc);

Future<bool?> _linux(final Directory proc) async {
  if (!proc.existsSync()) return null;
  final needle = eliteExecutable.toLowerCase();
  await for (final entry in proc.list(followLinks: false)) {
    final pid = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (int.tryParse(pid) == null) continue;
    try {
      final cmdline = await File('${entry.path}/cmdline').readAsString();
      if (cmdline.toLowerCase().contains(needle)) return true;
    } on Object {
      // Gone meanwhile, or not ours to read.
    }
  }
  return false;
}
