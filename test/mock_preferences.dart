import 'package:edna/preferences.dart'
    show MemoryPreferences, debugPreferences, forgetPreferences;

/// Gives the next `preferences()` a store of its own, in memory, holding
/// [values]: never the preferences of the machine the tests run on.
void mockPreferences([final Map<String, Object> values = const {}]) {
  debugPreferences = MemoryPreferences(values);
  forgetPreferences();
}
