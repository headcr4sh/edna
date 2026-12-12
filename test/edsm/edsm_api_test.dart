import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/edsm/edsm_client.dart' show edsmNearbyLimiter;
import 'package:edna/system_map/system_body.dart' show EdsmStatus;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// What EDSM refuses is kept like an answer: it is not asked again.
void main() {
  late int asked;
  late int status;

  EdsmApi api() => EdsmApi(
    client: MockClient((_) async {
      asked++;
      return http.Response(status == 200 ? '{"stations":[]}' : '', status);
    }),
    cache: EdsmCache(),
  );

  setUp(() {
    asked = 0;
    status = 400;
  });

  test(
    'refused bodies are not asked for again, not even after a restart',
    () async {
      expect((await api().bodies('Nowhere')).status, EdsmStatus.unavailable);
      expect((await api().bodies('Nowhere')).status, EdsmStatus.unavailable);
      expect(asked, 1);
    },
  );

  test('refused stations neither; other systems are asked', () async {
    final edsm = api();
    expect(await edsm.marketStations('Nowhere'), isNull);
    expect(await edsm.marketStations('Nowhere'), isNull);
    expect(asked, 1);
    status = 200;
    expect(await edsm.marketStations('Sol'), isEmpty);
    expect(asked, 2);
  });

  test('a 503 from the nearby search pauses only that endpoint', () async {
    const nearbyPath = '/api-v1/sphere-systems';
    const bodiesPath = '/api-system-v1/bodies';
    final requests = <String>[];
    var nearbyStatus = 503;
    final edsm = EdsmApi(
      client: MockClient((final request) async {
        final path = request.url.path;
        requests.add(path);
        return path == nearbyPath
            ? http.Response('[]', nearbyStatus)
            : http.Response('{"name":"Sol","bodies":[]}', 200);
      }),
    );
    addTearDown(edsm.close);

    expect(await edsm.nearby('Sol'), isEmpty);
    expect(await edsm.nearby('Colonia'), isEmpty);
    expect((await edsm.bodies('Sol')).status, EdsmStatus.ok);
    expect(requests, [nearbyPath, bodiesPath]);

    edsmNearbyLimiter.reset();
    nearbyStatus = 200;
    await edsm.nearby('Sol');
    expect(requests, [nearbyPath, bodiesPath, nearbyPath]);
  });
}
