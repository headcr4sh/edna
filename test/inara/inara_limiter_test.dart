import 'dart:convert' show jsonEncode;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/inara/inara_api.dart';
import 'package:edna/network/rate_limiter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Request, Response;
import 'package:http/testing.dart' show MockClient;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('after a refusal nothing is sent to Inara until it said so', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EdnaAppSettings().initialize();
    var requests = 0;
    final throttle = RateLimiter(
      'Inara',
      firstPause: inaraLimiter.firstPause,
      maxPause: inaraLimiter.maxPause,
    );
    final api = InaraApi(
      apiKey: 'key',
      limiter: throttle,
      httpClient: MockClient((final Request request) async {
        requests++;
        return Response(jsonEncode({}), 503, headers: {'retry-after': '3600'});
      }),
    );
    final event = InaraEvent('getCommanderProfile', <String, Object?>{});
    expect(await api.send([event]), isEmpty);
    expect(requests, 1);
    expect(
      throttle.blockedUntil!.difference(DateTime.now()).inMinutes,
      inInclusiveRange(59, 60),
    );
    expect(await api.send([event]), isEmpty);
    expect(requests, 1, reason: 'Inara asked for an hour of rest');
  });
}
