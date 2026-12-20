import 'dart:io' show Directory, File;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/exploration/survey_options.dart';
import 'package:edna/galaxy_map/view/map_options.dart';
import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/preferences.dart'
    show
        FilePreferences,
        debugPreferences,
        forgetPreferences,
        preferences,
        preferencesFile;
import 'package:path/path.dart' as path;
import 'package:edna/input/x52_display.dart' show X52Mode;
import 'package:flutter_test/flutter_test.dart';

import 'mock_preferences.dart';

void main() {
  test(
    'opening preferences preserves unknown settings but removes secrets',
    () async {
      mockPreferences({
        'app.mode': 'client',
        'network.pairedServers': '[]',
        'rescue.fuelRats.nickname': 'Jameson',
        'flutter.app.mode': 'server',
        'hardware.newerDevice': true,
        'edsm.apiKey': 'plain',
        'flutter.frontier.session': 'plain',
      });

      final prefs = await preferences();
      await prefs.setString('app.mode', 'server');

      expect(prefs.keys, {
        'app.mode',
        'network.pairedServers',
        'rescue.fuelRats.nickname',
        'flutter.app.mode',
        'hardware.newerDevice',
      });
      expect(prefs.getBool('hardware.newerDevice'), isTrue);
    },
  );

  test('a release build keeps what only developer builds read', () async {
    mockPreferences({
      'frontier.clientId': '0e3c1f5a-7d2b-4c8e-9a61-2f4b8d7c6e10',
      'frontier.redirectUri': 'https://edna.example:7500/oauth/callback',
    });

    final prefs = await preferences();

    expect(prefs.keys, {'frontier.clientId', 'frontier.redirectUri'});
  });

  test('everything shares one store', () async {
    final first = await preferences();
    await first.setString('app.mode', 'server');

    expect(identical(await preferences(), first), isTrue);
  });

  test('unreadable Galaxy Map options fall back to defaults', () async {
    mockPreferences({'galaxy.mapOptions': '{'});
    final settings = await EdnaAppSettings().initialize();
    expect(settings.galaxyMapOptions.isDefault, isTrue);
  });

  group('desktops', () {
    late Directory dir;
    late Map<String, String> Function() variables;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('edna_preferences');
      variables = HostEnvironment.variables;
    });
    tearDown(() {
      HostEnvironment.variables = variables;
      dir.deleteSync(recursive: true);
    });

    test('keep the preferences where XDG says', () {
      HostEnvironment.variables = () => {
        'HOME': '/home/cmdr',
        'XDG_CONFIG_HOME': '/home/cmdr/.dotfiles/config',
      };
      expect(
        preferencesFile().path,
        '/home/cmdr/.dotfiles/config/edna/preferences.json',
      );

      // Unset, or relative, which the specification says to ignore.
      HostEnvironment.variables = () => {'HOME': '/home/cmdr'};
      expect(
        preferencesFile().path,
        '/home/cmdr/.config/edna/preferences.json',
      );
      HostEnvironment.variables = () => {
        'HOME': '/home/cmdr',
        'XDG_CONFIG_HOME': 'config',
      };
      expect(
        preferencesFile().path,
        '/home/cmdr/.config/edna/preferences.json',
      );
    });

    test('Windows keeps them in the roaming application data', () {
      HostEnvironment.variables = () => {
        'APPDATA': r'C:\Users\cmdr\AppData\Roaming',
        'USERPROFILE': r'C:\Users\cmdr',
        'XDG_CONFIG_HOME': '/not/on/windows',
      };
      expect(
        preferencesFile(windows: true).path,
        r'C:\Users\cmdr\AppData\Roaming\edna\preferences.json',
      );

      HostEnvironment.variables = () => {'USERPROFILE': r'C:\Users\cmdr'};
      expect(
        preferencesFile(windows: true).path,
        r'C:\Users\cmdr\AppData\Roaming\edna\preferences.json',
      );
    });

    test('a file keeps every kind of value for the next start', () async {
      final file = File(path.join(dir.path, 'edna', 'preferences.json'));
      final prefs = await FilePreferences.open(file);
      await prefs.setString('app.mode', 'server');
      await prefs.setBool('mcp.enabled', true);
      await prefs.setInt('debug.logMaxMegabytes', 300);
      await prefs.setStringList('galaxy.layers', ['route', 'nebulae']);
      await prefs.setString('app.locale', 'de');
      await prefs.remove('app.locale');

      final next = await FilePreferences.open(file);
      expect(next.keys, {
        'app.mode',
        'mcp.enabled',
        'debug.logMaxMegabytes',
        'galaxy.layers',
      });
      expect(next.getString('app.mode'), 'server');
      expect(next.getBool('mcp.enabled'), isTrue);
      expect(next.getInt('debug.logMaxMegabytes'), 300);
      expect(next.getStringList('galaxy.layers'), ['route', 'nebulae']);
      // Of another kind: not the value asked for.
      expect(next.getBool('app.mode'), isNull);
      // Nothing written half is left behind.
      expect(dir.listSync(recursive: true).map((e) => e.path), [
        path.join(dir.path, 'edna'),
        file.path,
      ]);
    });

    test('the X52 backlight timeout survives a restart', () async {
      final file = File(path.join(dir.path, 'preferences.json'));
      Future<EdnaAppSettings> start() async {
        debugPreferences = await FilePreferences.open(file);
        forgetPreferences();
        return EdnaAppSettings().initialize();
      }

      final settings = await start();
      expect(settings.x52BacklightTimeout(X52Mode.one), 0);
      settings.setX52BacklightTimeout(X52Mode.one, 12);
      await (await preferences()).setBool('input.x52Display', true);
      expect((await start()).x52BacklightTimeout(X52Mode.one), 12);
    });

    test('Galaxy Map options survive restart alongside the layers', () async {
      final file = File(path.join(dir.path, 'preferences.json'));
      Future<EdnaAppSettings> start() async {
        debugPreferences = await FilePreferences.open(file);
        forgetPreferences();
        return EdnaAppSettings().initialize();
      }

      final settings = await start();
      settings.galaxyMapOptions = const GalaxyMapOptions().withValue(
        MapOption.starFar,
        75,
      );
      // Desktop writes are queued. Awaiting the next one also flushes the first.
      await (await preferences()).setStringList('galaxy.layers', ['route']);
      final restarted = await start();
      expect(restarted.galaxyMapOptions.starFar, 75);
      expect(restarted.galaxyLayers, {'route'});
      restarted.galaxyMapOptions = const GalaxyMapOptions();
      await (await preferences()).remove('galaxy.layers');
      expect((await start()).galaxyMapOptions.isDefault, isTrue);
    });

    test(
      'Explore keeps custom criteria and thresholds across restarts',
      () async {
        final file = File(path.join(dir.path, 'preferences.json'));
        Future<EdnaAppSettings> start() async {
          debugPreferences = await FilePreferences.open(file);
          forgetPreferences();
          return EdnaAppSettings().initialize();
        }

        final settings = await start();
        const options = SurveyOptions(
          interests: {BodyInterest.water: false, BodyInterest.firstToMap: true},
          starTypes: {StarInterest.neutron: false, StarInterest.classG: true},
          minimumBioSignalValue: 2500000,
          minimumBioValue: 5000000,
          curiosities: CuriosityOptions(
            enabled: false,
            disabled: {CuriosityKind.ringedMoon},
            thresholds: {CuriosityKind.highGravity: 2.5},
          ),
        );
        settings.surveyOptions = options;
        await (await preferences()).setString('app.locale', 'de');
        final restarted = await start();
        expect(restarted.surveyOptions.toJson(), options.toJson());
        restarted.surveyOptions = const SurveyOptions();
        await (await preferences()).remove('app.locale');
        expect((await start()).surveyOptions.isDefault, isTrue);
      },
    );

    test('a file which cannot be read is kept aside', () async {
      final file = File(path.join(dir.path, 'preferences.json'))
        ..writeAsStringSync('{"app.mode": ');

      final prefs = await FilePreferences.open(file);

      expect(prefs.keys, isEmpty);
      expect(File('${file.path}.broken').readAsStringSync(), '{"app.mode": ');
    });
  });
}
