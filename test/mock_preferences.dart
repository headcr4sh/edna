import 'package:edna/preferences.dart' show forgetPreferences;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart'
    show InMemorySharedPreferencesAsync;
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart'
    show SharedPreferencesAsyncPlatform;

/// Gives the next `preferences()` a store of its own, in memory, holding
/// [values]: never the preferences of the machine the tests run on.
void mockPreferences([final Map<String, Object> values = const {}]) {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.withData(Map.of(values));
  forgetPreferences();
}
