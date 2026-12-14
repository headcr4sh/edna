import 'dart:convert' show jsonDecode;

import 'package:dbus/dbus.dart';
import 'package:edna/desktop/desktop_bus.dart';
import 'package:edna/navigation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('gameStateProperties', () {
    test('takes what the summary knows', () {
      final summary = {
        'running': true,
        'loading': false,
        'status': {
          'online': true,
          'flags': ['docked', 'shieldsUp'],
          'BodyName': 'Sol 3',
        },
        'cmdr': {'name': 'Jameson'},
      };
      final props = gameStateProperties(summary, starSystem: 'Sol');
      expect(props['Running'], const DBusBoolean(true));
      expect(props['Commander'], const DBusString('Jameson'));
      expect(props['StarSystem'], const DBusString('Sol'));
      expect(props['Body'], const DBusString('Sol 3'));
      expect(props['Flags'], DBusArray.string(['docked', 'shieldsUp']));
      expect(jsonDecode(props['State']!.asString()), summary);
    });

    test('is empty, not missing, while nothing is known', () {
      final props = gameStateProperties({'running': false});
      expect(props['Running'], const DBusBoolean(false));
      expect(props['Commander'], const DBusString(''));
      expect(props['StarSystem'], const DBusString(''));
      expect(props['Body'], const DBusString(''));
      expect(props['Flags'], DBusArray.string([]));
    });
  });

  group('desktop pages', () {
    test('--page is read in both forms', () {
      expect(pageArgument(['--page', 'missions']), 'missions');
      expect(pageArgument(['--page=galaxy_map']), 'galaxy_map');
      expect(pageArgument(['--page']), isNull);
      expect(pageArgument([]), isNull);
    });

    test('only pages of the navigation, the preferences and About', () {
      expect(isDesktopPage('galaxy_map'), isTrue);
      expect(isDesktopPage('srv'), isTrue);
      expect(isDesktopPage('preferences'), isTrue);
      expect(isDesktopPage('help_about'), isTrue);
      expect(isDesktopPage('game_not_running'), isFalse);
      expect(isDesktopPage('nonsense'), isFalse);
    });

    test('an unknown page is not requested', () {
      pageRequest.value = null;
      requestDesktopPage('game_not_running');
      expect(pageRequest.value, isNull);
      requestDesktopPage('cargo');
      expect(pageRequest.value, 'cargo');
      pageRequest.value = null;
    });
  });
}
