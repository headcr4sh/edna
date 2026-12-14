import 'dart:convert';
import 'dart:io';

import 'package:edna/camera/screenshot_journal.dart';
import 'package:test/test.dart';

Map<String, dynamic> _photo(String file, {String? system = 'Sol'}) => {
  'event': 'Screenshot',
  'timestamp': '2026-12-14T10:16:39Z',
  'Filename': '\\ED_Pictures\\$file.bmp',
  'System': ?system,
};

const _location = {
  'event': 'Location',
  'StarSystem': 'Sol',
  'SystemAddress': 42,
};

void main() {
  test('only a confirmed arrival can supply a missing address', () {
    final names = ScreenshotNames()
      ..read({'event': 'Commander', 'Name': 'Artemis'})
      ..read(_location)
      ..read({'event': 'FSDTarget', 'Name': 'Vega', 'SystemAddress': 57})
      ..read({'event': 'Scan', 'SystemAddress': 60});
    final here = names.read(_photo('here', system: 'SOL'))!;
    expect(here.commander, 'Artemis');
    expect(here.systemAddress, '42');
    expect(names.read(_photo('away', system: 'Vega'))!.systemAddress, isNull);
    final menu = names.read(_photo('menu', system: null))!;
    expect(menu.commander, isNull);
    expect(menu.systemAddress, isNull);

    names.read({'event': 'FSDJump', 'StarSystem': 'Vega', 'SystemAddress': 57});
    expect(names.read(_photo('there', system: 'Vega'))!.systemAddress, '57');
    names.read({
      'event': 'CarrierJump',
      'StarSystem': 'Sol',
      'SystemAddress': '42',
    });
    expect(names.read(_photo('back'))!.systemAddress, '42');
    names.read({'event': 'Location', 'StarSystem': 'Sol'});
    expect(names.read(_photo('legacy'))!.systemAddress, isNull);
  });

  test('continued logs retain context, new sessions and sources clear it', () {
    final names = ScreenshotNames()
      ..read({'event': 'LoadGame', 'Commander': 'Artemis'})
      ..read(_location)
      ..read({'event': 'Fileheader', 'part': 2});
    final continued = names.read(_photo('continued'))!;
    expect(continued.commander, 'Artemis');
    expect(continued.systemAddress, '42');
    names.read({'event': 'Commander', 'Name': 'Hera'});
    final switched = names.read(_photo('switched'))!;
    expect(switched.commander, 'Hera');
    expect(switched.systemAddress, isNull);

    for (final end in ['Shutdown', 'Fileheader', 'clear']) {
      names
        ..read({'event': 'Commander', 'Name': 'Hera'})
        ..read(_location);
      if (end == 'clear') {
        names.clear();
      } else {
        names.read({'event': end, 'part': 1});
      }
      final next = names.read(_photo(end))!;
      expect(next.commander, isNull);
      expect(next.systemAddress, isNull);
    }
  });

  test(
    'historical imports isolate sessions and keep unsigned addresses',
    () async {
      final root = Directory.systemTemp.createTempSync('edna-screenshot-');
      addTearDown(() => root.deleteSync(recursive: true));
      void log(String suffix, List<Object> events) {
        File('${root.path}/Journal.$suffix.log').writeAsStringSync(
          events.map((e) => e is String ? e : jsonEncode(e)).join('\n'),
        );
      }

      log('210103125647.01', [
        {'event': 'Commander', 'Name': 'Artemis'},
        _location,
      ]);
      log('210103125647.02', [_photo('part2')]);
      log('2026-12-13T003205.01', [
        _photo('fresh'),
        {'event': 'LoadGame', 'Commander': 'Hera'},
        '{"event": "FSDJump", "StarSystem":"Sol", "SystemAddress":18446744073709551615}',
        _photo('wide'),
      ]);
      log('2026-12-13T003205.03', [_photo('gap')]);

      final history = await screenshotHistory(root);
      expect(history['part2.bmp']!.single.commander, 'Artemis');
      expect(history['part2.bmp']!.single.systemAddress, '42');
      for (final key in ['fresh.bmp', 'gap.bmp']) {
        expect(history[key]!.single.commander, isNull);
        expect(history[key]!.single.systemAddress, isNull);
      }
      expect(history['wide.bmp']!.single.commander, 'Hera');
      expect(history['wide.bmp']!.single.systemAddress, '18446744073709551615');
    },
  );
}
