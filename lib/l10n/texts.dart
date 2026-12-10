import 'package:edna/l10n/tr.dart' show TrLocale;

// Texts kept as data (JSON assets) rather than in code: one per language
// code, e.g. `{"en": "...", "de": "..."}`, English always there.

/// The texts by language code of [json].
Map<String, String> textsFromJson(final Object? json) => {
  if (json is Map)
    for (final MapEntry(:key, :value) in json.entries)
      if (value is String) '$key': value,
};

/// [texts] in the language of the app, else in English.
String? inAppLanguage(final Map<String, String> texts) =>
    texts[TrLocale.language] ?? texts['en'];
