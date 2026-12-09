import 'dart:convert' show jsonEncode;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/inara/inara_api.dart';
import 'package:edna/inara/inara_throttle.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Request, Response;
import 'package:http/testing.dart' show MockClient;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final start = DateTime.utc(2026, 12, 1, 12);

  group('InaraThrottle', () {
    late Duration gap;
    setUp(() => gap = InaraThrottle.minGap);
    tearDown(() => InaraThrottle.minGap = gap);

    test('two requests a minute at the most', () {
      InaraThrottle.minGap = const Duration(seconds: 30);
      fakeAsync((final async) {
        final throttle = InaraThrottle(clock: async.getClock(start).now);
        final at = <Duration>[];
        for (var i = 0; i < 4; i++) {
          throttle.acquire().then((_) => at.add(async.elapsed));
        }
        async.elapse(const Duration(minutes: 2));
        expect(at, const [
          Duration.zero,
          Duration(seconds: 30),
          Duration(seconds: 60),
          Duration(seconds: 90),
        ]);
      });
    });

    test('a failure pauses everything, longer each time', () {
      fakeAsync((final async) {
        final clock = async.getClock(start);
        final throttle = InaraThrottle(clock: clock.now);
        throttle.failed();
        expect(throttle.blockedUntil, start.add(InaraThrottle.firstPause));
        bool? allowed;
        throttle.acquire().then((final ok) => allowed = ok);
        async.flushMicrotasks();
        expect(allowed, isFalse);

        async.elapse(InaraThrottle.firstPause);
        expect(throttle.blockedUntil, isNull);
        throttle.failed();
        expect(
          throttle.blockedUntil,
          clock.now().add(InaraThrottle.firstPause * 2),
        );
        // Never longer than the longest pause ...
        for (var i = 0; i < 10; i++) {
          throttle.failed();
        }
        expect(throttle.blockedUntil, clock.now().add(InaraThrottle.maxPause));
        // ... and short again after a success.
        async.elapse(InaraThrottle.maxPause);
        throttle
          ..succeeded()
          ..failed();
        expect(
          throttle.blockedUntil,
          clock.now().add(InaraThrottle.firstPause),
        );
      });
    });

    test('Retry-After is honoured, within reason', () {
      fakeAsync((final async) {
        final clock = async.getClock(start);
        final throttle = InaraThrottle(clock: clock.now);
        throttle.failed(retryAfter: const Duration(hours: 2));
        expect(throttle.blockedUntil, start.add(const Duration(hours: 2)));
        throttle.reset();
        throttle.failed(retryAfter: const Duration(days: 30));
        expect(throttle.blockedUntil, start.add(InaraThrottle.maxRetryAfter));
      });
      expect(InaraThrottle.retryAfterOf('3600'), const Duration(hours: 1));
      expect(
        InaraThrottle.retryAfterOf('Tue, 01 Dec 2026 13:00:00 GMT', now: start),
        const Duration(hours: 1),
      );
      expect(InaraThrottle.retryAfterOf('soon'), isNull);
      expect(InaraThrottle.retryAfterOf(null), isNull);
    });
  });

  test('after a refusal nothing is sent to Inara until it said so', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EdnaAppSettings().initialize();
    var requests = 0;
    final throttle = InaraThrottle();
    final api = InaraApi(
      apiKey: 'key',
      throttle: throttle,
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
