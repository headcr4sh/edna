import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/edsm/edsm_client.dart' show edsmLimiter;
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

  test('a failure which is no refusal is not kept', () async {
    status = 503;
    final edsm = api();
    await edsm.nearby('Sol');
    expect(asked, 1);
    // A 503 pauses EDSM, see `edsmLimiter`; once the pause is over, EDSM is
    // asked again - unlike after a refusal.
    edsmLimiter.reset();
    await edsm.nearby('Sol');
    expect(asked, 2);
  });
}
