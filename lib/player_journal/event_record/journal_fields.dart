/// Safe, typed access to the fields of a journal event.
///
/// Frontier adds, drops and retypes fields between game versions (a count may
/// be written as `3` in one build and `3.0` in another, a field may be missing
/// on a console port). None of the getters here throws: a field that is
/// missing or of an unexpected type reads as `null`, so a single odd line never
/// keeps a record from being built.
class JournalFields {
  final Map<String, dynamic> json;

  const JournalFields(this.json);

  /// Whether the event has a field called [key], whatever its value.
  bool has(final String key) => json.containsKey(key);

  /// The text in [key], `null` unless it is a string.
  String? string(final String key) {
    final value = json[key];
    return value is String ? value : null;
  }

  /// The whole number in [key]. A number written with a fraction of zero
  /// (`3.0`) counts as whole, because the game writes some counts that way.
  int? integer(final String key) {
    final value = json[key];
    if (value is int) return value;
    if (value is double &&
        value.isFinite &&
        value == value.truncateToDouble()) {
      return value.toInt();
    }
    return null;
  }

  /// The number in [key], whether written as integer or with a fraction.
  double? decimal(final String key) {
    final value = json[key];
    return value is num ? value.toDouble() : null;
  }

  /// The truth value in [key]. Older journals sometimes write `0` and `1`.
  bool? boolean(final String key) {
    final value = json[key];
    if (value is bool) return value;
    if (value is int && (value == 0 || value == 1)) return value == 1;
    return null;
  }

  /// The list in [key], `null` unless it is a list.
  List<dynamic>? list(final String key) {
    final value = json[key];
    return value is List ? value : null;
  }

  /// The JSON objects of the list in [key]. Entries which are not objects are
  /// left out, which keeps typed parsing of list entries simple.
  List<Map<String, dynamic>>? objects(final String key) =>
      list(key)?.whereType<Map<String, dynamic>>().toList(growable: false);

  /// The JSON object in [key], `null` unless it is an object.
  Map<String, dynamic>? map(final String key) {
    final value = json[key];
    return value is Map<String, dynamic> ? value : null;
  }

  /// The text in [key] as the player sees it: the game writes internal names
  /// (`$int_engine_size6_class5_name;`, `$MISSION_Delivery_name;`) into [key]
  /// and their translation into `[key]_Localised` - but only for some values.
  /// This prefers the translation and falls back to the raw value.
  String? localised(final String key) =>
      string('${key}_Localised') ?? string(key);

  /// The point in time in [key], `null` unless it is an ISO 8601 timestamp.
  DateTime? dateTime(final String key) {
    final value = string(key);
    return value == null ? null : DateTime.tryParse(value);
  }
}
