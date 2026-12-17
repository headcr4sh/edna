import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/exploration/geo_prediction.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

const _body = SurveyBody(id: 1, name: 'Test 1');

SystemBody _scan(Map<String, Object> fields) => SystemBody.fromScan({
  'BodyName': _body.name,
  'BodyID': _body.id,
  ...fields,
})!;

void main() {
  test('geology uses class, volcanism aliases and intensity', () {
    List<String> geo(String type, String volcanism) => predictGeoFeatures(
      _body.copyWith(geo: 2),
      _scan({'PlanetClass': type, 'Volcanism': volcanism}),
    );
    expect(
      geo('Metal rich body', 'metallic magma volcanism'),
      unorderedEquals(['Sulphur Dioxide Fumarole', 'Sulphur Dioxide Gas Vent']),
    );
    expect(
      geo('Rocky body', 'minor metallic magma volcanism'),
      unorderedEquals([
        'Sulphur Dioxide Fumarole',
        'Sulphur Dioxide Gas Vent',
        'Iron Magma Lava Spout',
      ]),
    );
    expect(
      geo('High metal content body', 'major rocky magma volcanism'),
      unorderedEquals([
        'Sulphur Dioxide Fumarole',
        'Sulphur Dioxide Gas Vent',
        'Silicate Vapour Gas Vent',
        'Silicate Magma Lava Spout',
      ]),
    );
    expect(
      geo('Icy body', 'minor ammonia magma volcanism'),
      unorderedEquals(['Ammonia Ice Geyser', 'Ammonia Ice Fumarole']),
    );
    expect(geo('Rocky ice body', 'minor water magma volcanism'), [
      'Water Ice Fumarole',
    ]);
    expect(
      geo('Rocky ice world', 'Major Water Magma'),
      unorderedEquals([
        'Water Ice Geyser',
        'Water Ice Fumarole',
        'Water Gas Vent',
      ]),
    );
    expect(geo('Rocky body', 'No volcanism'), isEmpty);
  });

  test('DSS count does not hide other possible geological features', () {
    final source = _scan({
      'PlanetClass': 'Icy body',
      'Volcanism': 'carbon dioxide geysers volcanism',
    });
    final body = _body.copyWith(
      geo: 1,
      geologicalFeatures: {
        canonnCodex[1400259]!.symbol: 'Carbon Dioxide Ice Geyser',
      },
    );
    expect(predictGeoFeatures(_body, source), isEmpty);
    expect(predictGeoFeatures(body, source), ['Carbon Dioxide Ice Fumarole']);
  });
}
