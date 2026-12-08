import 'package:edna/app_settings.dart';
import 'package:edna/edsm/edsm_throttle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('EdsmThrottle', () {
    late DateTime now;
    late EdsmThrottle throttle;
    late int sent;

    EdsmClient client(final http.Response Function() answer) => EdsmClient(
      MockClient((_) async {
        sent++;
        return answer();
      }),
      throttle,
    );

    setUp(() {
      now = DateTime.utc(2026, 12, 8, 12);
      throttle = EdsmThrottle(clock: () => now);
      sent = 0;
    });

    test('after a 429 EDSM is not asked until Retry-After', () async {
      final edsm = client(
        () => http.Response('', 429, headers: {'retry-after': '120'}),
      );
      final first = await edsm.get(Uri.https('www.edsm.net', '/api-v1/x'));
      expect(first.statusCode, 429);
      expect(throttle.blockedUntil, now.add(const Duration(seconds: 120)));
      for (var i = 0; i < 5; i++) {
        await expectLater(
          edsm.get(Uri.https('www.edsm.net', '/api-v1/x')),
          throwsA(isA<EdsmRateLimited>()),
        );
      }
      expect(sent, 1, reason: 'nothing more went to EDSM');
      now = now.add(const Duration(seconds: 121));
      expect(throttle.blockedUntil, isNull);
    });

    test('without Retry-After the pause doubles', () async {
      final edsm = client(() => http.Response('', 429));
      await edsm.get(Uri.https('www.edsm.net', '/a'));
      expect(throttle.blockedUntil, now.add(EdsmThrottle.firstPause));
      now = now.add(EdsmThrottle.firstPause + const Duration(seconds: 1));
      await edsm.get(Uri.https('www.edsm.net', '/a'));
      expect(throttle.blockedUntil, now.add(EdsmThrottle.firstPause * 2));
    });

    test('with no requests left, they fail until the reset', () async {
      final edsm = client(
        () => http.Response(
          '{}',
          200,
          headers: {'x-rate-limit-remaining': '0', 'x-rate-limit-reset': '600'},
        ),
      );
      await edsm.get(Uri.https('www.edsm.net', '/a'));
      await expectLater(
        edsm.get(Uri.https('www.edsm.net', '/a')),
        throwsA(isA<EdsmRateLimited>()),
      );
      expect(sent, 1);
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
