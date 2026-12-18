import 'dart:convert' show JsonEncoder, jsonDecode;
import 'dart:io' show File, Platform;

import 'package:edna/app_settings.dart'
    show settingsPreferenceKeys, settingsPreferencePrefixes;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/network/trust.dart' show trustPreferenceKeys;
import 'package:edna/web_client/web_connection.dart' show webPreferenceKeys;
import 'package:edna/window/window_state.dart' show DesktopWindow;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart'
    show SharedPreferencesWithCache, SharedPreferencesWithCacheOptions;

/// The settings of E.D.N.A.: strings, flags, numbers and lists of strings by
/// key. Reads are answered at once; writes take effect at once and reach the
/// disk in the background, one after the other.
abstract interface class Preferences {
  Set<String> get keys;
  String? getString(String key);
  bool? getBool(String key);
  int? getInt(String key);
  List<String>? getStringList(String key);
  Future<void> setString(String key, String value);
  Future<void> setBool(String key, bool value);
  Future<void> setInt(String key, int value);
  Future<void> setStringList(String key, List<String> value);
  Future<void> remove(String key);
}

/// The preferences of this instance, one store shared by everything which
/// keeps a setting.
///
/// On desktops (Linux, macOS, Windows) a file of E.D.N.A.'s own, see
/// [preferencesFile]; on mobile devices and in the browser the store of the
/// platform (`shared_preferences`). Opened, they are rid of every key no part of
/// E.D.N.A. uses any longer, see [isPreferenceKey].
Future<Preferences> preferences() => _preferences ??= _open();

Future<Preferences>? _preferences;

Future<Preferences> _open() async {
  final preferences =
      debugPreferences ??
      (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)
          ? await FilePreferences.open(
              preferencesFile(windows: Platform.isWindows),
            )
          : _PlatformPreferences(
              await SharedPreferencesWithCache.create(
                cacheOptions: const SharedPreferencesWithCacheOptions(),
              ),
            ));
  // Only carry over consent when both previous controls were enabled.
  if (preferences.getBool('hardware.darkMount') == null &&
      preferences.getBool('hardware.darkMountKeysOn') == true &&
      preferences.getBool('hardware.lampArray') == true &&
      (preferences.getStringList('hardware.lampArrayOff') ?? []).isEmpty) {
    await preferences.setBool('hardware.darkMount', true);
  }
  for (final key in preferences.keys.toList()) {
    if (!isPreferenceKey(key)) await preferences.remove(key);
  }
  return preferences;
}

/// Where desktops keep the preferences.
///
/// Linux and macOS follow the XDG Base Directory Specification:
/// `$XDG_CONFIG_HOME/edna/preferences.json`, and
/// `~/.config/edna/preferences.json` while that is not set (or not an
/// absolute path, which the specification says to ignore). In the Flatpak,
/// `XDG_CONFIG_HOME` is the one of the app
/// (`~/.var/app/com.cathive.edna/config`); in the sandbox of macOS, `HOME` is
/// the container of the app.
///
/// Windows keeps the settings of a user's programs in their roaming
/// application data: `%APPDATA%\edna\preferences.json`
/// (`C:\Users\<name>\AppData\Roaming\edna\preferences.json`).
File preferencesFile({final bool windows = false}) {
  if (windows) {
    final appData =
        HostEnvironment.variable('APPDATA') ??
        path.windows.join(
          HostEnvironment.variable('USERPROFILE') ?? '',
          'AppData',
          'Roaming',
        );
    return File(path.windows.join(appData, 'edna', 'preferences.json'));
  }
  final config = HostEnvironment.variable('XDG_CONFIG_HOME');
  final base = config != null && path.isAbsolute(config)
      ? config
      : path.join(HostEnvironment.variable('HOME') ?? '', '.config');
  return File(path.join(base, 'edna', 'preferences.json'));
}

/// Whether some part of E.D.N.A. keeps a preference under [key] - in any
/// build: keys only a developer's build reads count as well.
///
/// Every owner of preferences lists its keys; a key of a setting E.D.N.A.
/// dropped, or one of the plugin's old interface (`flutter.`), is none.
bool isPreferenceKey(final String key) =>
    key == DesktopWindow.preferenceKey ||
    settingsPreferenceKeys.contains(key) ||
    trustPreferenceKeys.contains(key) ||
    webPreferenceKeys.contains(key) ||
    settingsPreferencePrefixes.any(key.startsWith);

/// Stands in for the store [preferences] opens: for tests.
@visibleForTesting
Preferences? debugPreferences;

/// Makes the next [preferences] open the store anew: for tests, which give
/// each test a store of its own.
@visibleForTesting
void forgetPreferences() => _preferences = null;

/// Preferences held in memory only: for tests, and the base of
/// [FilePreferences].
class MemoryPreferences implements Preferences {
  MemoryPreferences([final Map<String, Object> values = const {}])
    : _values = Map.of(values);

  final Map<String, Object> _values;

  @override
  Set<String> get keys => _values.keys.toSet();

  T? _get<T>(final String key) => switch (_values[key]) {
    final T value => value,
    _ => null,
  };

  @override
  String? getString(final String key) => _get(key);

  @override
  bool? getBool(final String key) => _get(key);

  @override
  int? getInt(final String key) => _get(key);

  @override
  List<String>? getStringList(final String key) =>
      _get<List<Object?>>(key)?.whereType<String>().toList();

  Future<void> _set(final String key, final Object? value) {
    if (value == null) {
      if (_values.remove(key) == null) return Future.value();
    } else {
      _values[key] = value;
    }
    return _changed();
  }

  /// Called after every change of the values.
  Future<void> _changed() => Future.value();

  @override
  Future<void> setString(final String key, final String value) =>
      _set(key, value);

  @override
  Future<void> setBool(final String key, final bool value) => _set(key, value);

  @override
  Future<void> setInt(final String key, final int value) => _set(key, value);

  @override
  Future<void> setStringList(final String key, final List<String> value) =>
      _set(key, List<String>.of(value));

  @override
  Future<void> remove(final String key) => _set(key, null);
}

/// Preferences kept in a JSON file, written anew after every change: first
/// beside it, then moved in its place, so that a crash leaves the old file or
/// the new one, never half of one.
class FilePreferences extends MemoryPreferences {
  FilePreferences._(this.file, super.values);

  final File file;

  /// The writes, one after the other: an older state never overwrites a
  /// newer one.
  Future<void> _writes = Future.value();

  /// Reads [file]; one which cannot be read is moved aside (next to it, with
  /// `.broken` appended) and E.D.N.A. starts with no settings.
  static Future<FilePreferences> open(final File file) async {
    var values = <String, Object>{};
    if (await file.exists()) {
      try {
        values = (jsonDecode(await file.readAsString()) as Map<String, Object?>)
            .map((key, value) => MapEntry(key, value!));
      } on Object catch (error) {
        app.log(
          'The preferences in ${file.path} cannot be read ($error); they are '
          'kept as ${file.path}.broken and E.D.N.A. starts without them.',
          name: 'Preferences',
          level: 900,
        );
        await file.rename('${file.path}.broken');
      }
    }
    return FilePreferences._(file, values);
  }

  @override
  Future<void> _changed() {
    final json = const JsonEncoder.withIndent('  ').convert(_values);
    return _writes = _writes.then((_) async {
      try {
        await file.parent.create(recursive: true);
        final next = File('${file.path}.new');
        await next.writeAsString(json, flush: true);
        await next.rename(file.path);
      } on Object catch (error) {
        app.log(
          'The preferences cannot be written to ${file.path}: $error',
          name: 'Preferences',
          level: 1000,
        );
      }
    });
  }
}

/// The store of the platform, see `shared_preferences`.
class _PlatformPreferences implements Preferences {
  _PlatformPreferences(this._store);

  final SharedPreferencesWithCache _store;

  @override
  Set<String> get keys => _store.keys;

  @override
  String? getString(final String key) => _store.getString(key);

  @override
  bool? getBool(final String key) => _store.getBool(key);

  @override
  int? getInt(final String key) => _store.getInt(key);

  @override
  List<String>? getStringList(final String key) => _store.getStringList(key);

  @override
  Future<void> setString(final String key, final String value) =>
      _store.setString(key, value);

  @override
  Future<void> setBool(final String key, final bool value) =>
      _store.setBool(key, value);

  @override
  Future<void> setInt(final String key, final int value) =>
      _store.setInt(key, value);

  @override
  Future<void> setStringList(final String key, final List<String> value) =>
      _store.setStringList(key, value);

  @override
  Future<void> remove(final String key) => _store.remove(key);
}
