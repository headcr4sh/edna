import 'dart:ui' show PlatformDispatcher;

import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/l10n/de/all.dart' show germanStrings;
import 'package:flutter/widgets.dart' show Locale, basicLocaleListResolution;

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
  static String get language => _language ?? deviceLocale().languageCode;

  static set language(final String? value) => _language = value;
}

/// The language of the device, as far as E.D.N.A. speaks it: the first of
/// the languages the player chose for the device which E.D.N.A. has, else
/// English. Flutter resolves the same way when no language is chosen.
///
/// [locales] stand in for the device's in tests.
Locale deviceLocale([final List<Locale>? locales]) =>
    basicLocaleListResolution(locales ?? PlatformDispatcher.instance.locales, [
      // Flutter falls back on the first: English, as [tr] does.
      const Locale('en'),
      ...AppLocalizations.supportedLocales.where((l) => l.languageCode != 'en'),
    ]);
