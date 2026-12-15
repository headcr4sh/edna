import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/l10n/tr.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import '../mock_preferences.dart';
import 'package:edna/preferences.dart' show preferences;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => TrLocale.language = null);
  tearDown(() => TrLocale.language = null);

  test('the device language is the first one the app has', () {
    expect(deviceLocale(const [Locale('de', 'AT')]), const Locale('de'));
    expect(deviceLocale(const [Locale('it', 'IT')]), const Locale('it'));
    // Japanese first, French second: French, not English.
    expect(
      deviceLocale(const [Locale('ja', 'JP'), Locale('fr', 'FR')]),
      const Locale('fr'),
    );
    // Nothing the app has: English.
    expect(deviceLocale(const [Locale('ja', 'JP')]), const Locale('en'));
  });

  test('tr follows the language set, else the device', () {
    TrLocale.language = 'de';
    expect(TrLocale.language, 'de');
    TrLocale.language = null;
    expect(TrLocale.language, deviceLocale().languageCode);
  });

  test('no language chosen follows the device', () async {
    mockPreferences(<String, Object>{});
    final settings = await EdnaAppSettings().initialize();
    expect(settings.locale, isNull);
  });

  test('a language chosen is kept, one the app lacks is ignored', () async {
    mockPreferences(<String, Object>{'app.locale': 'de'});
    var settings = await EdnaAppSettings().initialize();
    expect(settings.locale, const Locale('de'));

    mockPreferences(<String, Object>{'app.locale': 'ja'});
    settings = await EdnaAppSettings().initialize();
    expect(settings.locale, isNull);
  });

  test('choosing the device again forgets the language chosen', () async {
    mockPreferences(<String, Object>{'app.locale': 'de'});
    final settings = await EdnaAppSettings().initialize();
    settings.locale = null;
    await Future<void>.delayed(Duration.zero);
    final prefs = await preferences();
    expect(prefs.getString('app.locale'), isNull);
    expect(settings.locale, isNull);
  });
}
