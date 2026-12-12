import 'package:edna/edsm/edsm_client.dart' show edsmLimiter;
import 'package:edna/inara/inara_api.dart' show inaraLimiter;
import 'package:edna/network/rate_limiter.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// What every service E.D.N.A. talks to gets from [RateLimiter]; the limits
/// of each are tested with the service.
void main() {
  final start = DateTime.utc(2026, 12, 10, 12);

  RateLimiter limiter(
    final FakeAsync async, {
    final Duration minGap = Duration.zero,
    final Duration? maxWait,
  }) => RateLimiter(
    'Test',
    minGap: minGap,
    maxWait: maxWait,
    clock: async.getClock(start).now,
  );

  test('requests start a gap apart, each in its turn', () {
    fakeAsync((async) {
      final l = limiter(async, minGap: const Duration(seconds: 30));
      final at = <Duration>[];
      for (var i = 0; i < 4; i++) {
        l.acquire().then((_) => at.add(async.elapsed));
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

  test('a turn further off than maxWait is not waited for', () {
    fakeAsync((async) {
      final l = limiter(
        async,
        minGap: const Duration(seconds: 10),
        maxWait: const Duration(seconds: 15),
      );
      Object? error;
      for (var i = 0; i < 3; i++) {
        l.acquire().catchError((final Object e) => error = e);
      }
      async.flushMicrotasks();
      // The third would wait 20 s.
      expect(error, isA<RateLimited>());
    });
  });

  test('429 and 503 stop all requests for as long as asked', () {
    fakeAsync((async) {
      final l = limiter(async);
      expect(l.observe(429, {'retry-after': '120'}), isTrue);
      expect(l.blockedUntil, start.add(const Duration(minutes: 2)));
      Object? error;
      l.acquire().catchError((final Object e) => error = e);
      async.flushMicrotasks();
      expect(error, isA<RateLimited>());

      // A Retry-After shorter than the pause does not shorten it.
      async.elapse(const Duration(minutes: 2));
      expect(l.waiting, isFalse);
      l.observe(503, {'retry-after': '1'});
      expect(l.blockedUntil, async.getClock(start).now().add(l.firstPause * 2));
    });
  });

  test('Retry-After as an HTTP date, and no longer than a day', () {
    fakeAsync((async) {
      final l = limiter(async);
      l.observe(429, {'retry-after': 'Thu, 10 Dec 2026 13:00:00 GMT'});
      expect(l.blockedUntil, start.add(const Duration(hours: 1)));
      l.reset();
      l.observe(429, {'retry-after': '99999999'});
      expect(l.blockedUntil, start.add(l.maxRetryAfter));
    });
    expect(retryAfterOf('3600'), const Duration(hours: 1));
    expect(
      retryAfterOf('Thu, 10 Dec 2026 13:00:00 GMT', now: start),
      const Duration(hours: 1),
    );
    expect(retryAfterOf('soon'), isNull);
    expect(retryAfterOf('-1'), isNull);
    expect(retryAfterOf(null), isNull);
  });

  test('without Retry-After the pause doubles up to the longest', () {
    fakeAsync((async) {
      final clock = async.getClock(start);
      final l = limiter(async);
      l.failed();
      expect(l.blockedUntil, start.add(l.firstPause));
      async.elapse(l.firstPause);
      l.failed();
      expect(l.blockedUntil, clock.now().add(l.firstPause * 2));
      for (var i = 0; i < 10; i++) {
        l.failed();
      }
      expect(l.blockedUntil, clock.now().add(l.maxPause));
      // Short again after a success.
      async.elapse(l.maxPause);
      l
        ..observe(200, const {})
        ..failed();
      expect(l.blockedUntil, clock.now().add(l.firstPause));
    });
  });

  test('any other answer is no reason to wait', () {
    fakeAsync((async) {
      final l = limiter(async);
      for (final status in [200, 304, 400, 404, 500]) {
        expect(l.observe(status, const {}), isFalse);
      }
      expect(l.waiting, isFalse);
    });
  });

  test('with few requests left they are spread until the reset', () {
    fakeAsync((async) {
      final l = limiter(async, maxWait: const Duration(seconds: 15));
      l.observe(200, {
        'x-rate-limit-remaining': '10',
        'x-rate-limit-reset': '60',
      });
      final at = <Duration>[];
      l.acquire().then((_) => at.add(async.elapsed));
      async.elapse(const Duration(seconds: 10));
      expect(at, [const Duration(seconds: 6)]);

      // None left: not before the reset, which is too far off to wait.
      l.observe(200, {
        'x-rate-limit-remaining': '0',
        'x-rate-limit-reset': '600',
      });
      Object? error;
      l.acquire().catchError((final Object e) => error = e);
      async.flushMicrotasks();
      expect(error, isA<RateLimited>());
    });
  });

  test('the client sends only what applies through the limiter', () async {
    var sent = 0;
    final l = RateLimiter('Test');
    final client = RateLimitedClient(
      MockClient((_) async {
        sent++;
        return http.Response('', 429);
      }),
      l,
      applies: (url) => url.host == 'limited.test',
    );
    await client.get(Uri.https('limited.test', '/a'));
    await expectLater(
      client.get(Uri.https('limited.test', '/a?apiKey=secret')),
      throwsA(
        isA<RateLimited>().having(
          (e) => '$e',
          'text',
          isNot(contains('secret')),
        ),
      ),
    );
    expect((await client.get(Uri.https('other.test', '/'))).statusCode, 429);
    expect(sent, 2);
  });

  test('the limits of the services', () {
    expect(edsmLimiter.maxWait, const Duration(seconds: 15));
    expect(inaraLimiter.firstPause, const Duration(minutes: 5));
    expect(inaraLimiter.maxPause, const Duration(hours: 1));
  });

  test('a pause is told, and one of an earlier run kept', () {
    fakeAsync((async) {
      final told = <DateTime?>[];
      final l = limiter(async)..onBlocked = told.add;
      l.failed(retryAfter: const Duration(hours: 1));
      expect(told.single, start.add(const Duration(hours: 1)));

      // The next run starts with what was told.
      final next = limiter(async)..blockUntil(told.single!);
      expect(next.waiting, isTrue);
      expect(next.acquire, throwsA(isA<RateLimited>()));
      async.elapse(const Duration(hours: 1));
      expect(next.waiting, isFalse);

      // A pause over is no pause; a new key ends one.
      limiter(async).blockUntil(start);
      l.reset();
      expect(told.last, isNull);
    });
  });
}
