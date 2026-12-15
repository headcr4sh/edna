import 'package:edna/app_settings.dart'
    show settingsPreferenceKeys, settingsPreferencePrefixes;
import 'package:edna/network/trust.dart' show trustPreferenceKeys;
import 'package:edna/web_client/web_connection.dart' show webPreferenceKeys;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart'
    show SharedPreferencesWithCache, SharedPreferencesWithCacheOptions;

/// The preferences of this instance: one cache, shared by everything which
/// keeps a setting, so no part reads what another one already replaced.
///
/// Reads are answered from the cache at once; writes go to the cache at once
/// and to the platform's store in the background. Opened, they are rid of
/// every key no part of E.D.N.A. uses any longer, see [isPreferenceKey].
Future<SharedPreferencesWithCache> preferences() => _preferences ??= _open();

Future<SharedPreferencesWithCache>? _preferences;

Future<SharedPreferencesWithCache> _open() async {
  final preferences = await SharedPreferencesWithCache.create(
    cacheOptions: const SharedPreferencesWithCacheOptions(),
  );
  for (final key in preferences.keys) {
    if (!isPreferenceKey(key)) await preferences.remove(key);
  }
  return preferences;
}

/// Whether some part of E.D.N.A. keeps a preference under [key] - in any
/// build: keys only a developer's build reads count as well.
///
/// Every owner of preferences lists its keys; a key of a setting E.D.N.A.
/// dropped, or one of the plugin's old interface (`flutter.`), is none.
bool isPreferenceKey(final String key) =>
    settingsPreferenceKeys.contains(key) ||
    trustPreferenceKeys.contains(key) ||
    webPreferenceKeys.contains(key) ||
    settingsPreferencePrefixes.any(key.startsWith);

/// Makes the next [preferences] open the store anew: for tests, which give
/// each test a store of its own.
@visibleForTesting
void forgetPreferences() => _preferences = null;
