import 'package:edna/app_settings.dart';
import 'package:edna/edsm/edsm_client.dart';
import 'package:edna/network/rate_limiter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('EdsmClient', () {
    late DateTime now;
    late RateLimiter limiter;
    late int sent;

    EdsmClient client(final http.Response Function() answer) => EdsmClient(
      MockClient((_) async {
        sent++;
        return answer();
      }),
      limiter,
    );

    setUp(() {
      now = DateTime.utc(2026, 12, 8, 12);
      limiter = RateLimiter('EDSM', clock: () => now);
      sent = 0;
    });

    test('after a 429 EDSM is not asked until Retry-After', () async {
      final edsm = client(
        () => http.Response('', 429, headers: {'retry-after': '120'}),
      );
      final first = await edsm.get(Uri.https('www.edsm.net', '/api-v1/x'));
      expect(first.statusCode, 429);
      expect(limiter.blockedUntil, now.add(const Duration(seconds: 120)));
      for (var i = 0; i < 5; i++) {
        await expectLater(
          edsm.get(Uri.https('www.edsm.net', '/api-v1/x')),
          throwsA(isA<RateLimited>()),
        );
      }
      expect(sent, 1, reason: 'nothing more went to EDSM');
      now = now.add(const Duration(seconds: 121));
      expect(limiter.blockedUntil, isNull);
    });

    test('other hosts are not held up', () async {
      final edsm = client(() => http.Response('', 429));
      await edsm.get(Uri.https('www.edsm.net', '/a'));
      final other = await edsm.get(Uri.https('example.org', '/'));
      expect(other.statusCode, 429);
      expect(sent, 2);
    });
  });

  group('API keys', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await EdnaAppSettings().initialize();
    });

    test('nothing is sent to EDSM or Inara without a key', () async {
      final settings = EdnaAppSettings();
      settings.edsmSendData = true;
      settings.inaraSendData = true;
      await pumpEventQueue();
      expect(settings.edsmSendData, isFalse);
      expect(settings.inaraSendData, isFalse);

      settings.edsmApiKey = 'k';
      settings.inaraApiKey = 'k';
      await pumpEventQueue();
      expect(settings.edsmSendData, isTrue);
      expect(settings.inaraSendData, isTrue);

      // Removing the key stops sending, whatever the switch said.
      settings.edsmApiKey = '';
      settings.inaraApiKey = '';
      await pumpEventQueue();
      expect(settings.edsmSendData, isFalse);
      expect(settings.inaraSendData, isFalse);
    });
  });
}
