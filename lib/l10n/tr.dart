import 'dart:ui' show PlatformDispatcher;

import 'package:edna/l10n/de/all.dart' show germanStrings;

/// Translates user visible text which is not part of the generated
/// localizations (`app_*.arb`).
///
/// The English text is its own key: `tr('Log out')`. Values which vary are
/// named in the text and given as [args]: `tr('Logged in as {user}',
/// {'user': name})`. German is looked up in [germanStrings]; text without a
/// translation - and every other language - is shown as written.
///
/// Widgets which call [tr] cannot be `const`. The app rebuilds everything when
/// the language changes, see [TrLocale.language].
String tr(final String english, [final Map<String, Object?> args = const {}]) {
  var text = TrLocale.language == 'de'
      ? germanStrings[english] ?? english
      : english;
  for (final entry in args.entries) {
    text = text.replaceAll('{${entry.key}}', '${entry.value}');
  }
  return text;
}

/// The language [tr] translates into.
abstract final class TrLocale {
  static String? _language;

  /// The language code, the one of the device until the app says otherwise.
  static String get language =>
      _language ?? PlatformDispatcher.instance.locale.languageCode;

  static set language(final String? value) => _language = value;
}
