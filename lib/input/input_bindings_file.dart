import 'dart:io' show File, Platform;
import 'package:path/path.dart' as path;

File inputBindingsCustomFile() {
  final String edCustomBindingsPath;
  if (Platform.isWindows) {
    final userHomePath = Platform.environment['USERPROFILE'];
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
        'Custom.4.2.binds');
  } else if (Platform.isLinux) {
    final userHomePath = Platform.environment['HOME'];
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
      'Custom.4.2.binds'
    ]);
  } else {
    throw Exception('Custom input binding configuration not found');
  }
  return File(edCustomBindingsPath);
}
