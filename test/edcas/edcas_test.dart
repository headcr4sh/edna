import 'dart:convert' show jsonEncode;

import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/edcas/edcas.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/rate_limiter.dart' show RateLimited;
import 'package:edna/network/service_health.dart';
import 'package:edna/news/local_news.dart';
import 'package:edna/status/local_news_page.dart';
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _sol = 10477373803;

/// As `GET /api/v1/systems/10477373803/tick-prediction` answered on
/// 2026-12-12, with a field E.D.N.A. does not show.
final _prediction = {
  'system_address': _sol,
  'last_tick': '2026-12-12T18:58:21Z',
  'next_tick': '2026-12-13T18:27:00Z',
  'window_minutes': 24,
  'samples': 15,
  'slots_per_day': 1,
  'extra': 'not kept',
};

void main() {
  tearDown(() => ExternalAccess.allowed = true);

  test('a prediction is read as EDCAS gives it', () {
    final t = EdcasTick.tryFromJson(_sol, _prediction)!;
    expect(t.lastTick, DateTime.utc(2026, 12, 12, 18, 58, 21));
    expect(t.nextTick, DateTime.utc(2026, 12, 13, 18, 27));
    expect(t.windowMinutes, 24);
    expect(t.samples, 15);
    expect(t.url.toString(), 'https://edcas.de/system/10477373803');
    expect(EdcasTick.tryFromJson(_sol, null), isNull);
    expect(EdcasTick.tryFromJson(_sol, {'next_tick': 'soon'}), isNull);
  });

  group('the fetcher', () {
    late List<http.Request> seen;
    var allowed = true;
    DirectFetchers fetchers(
      final http.Response Function() answer, {
      final Duration minGap = Duration.zero,
    }) => DirectFetchers(
      client: MockClient((request) async {
        seen.add(request);
        return answer();
      }),
      minGap: minGap,
      edcasAllowed: () => allowed,
    );
    setUp(() {
      seen = [];
      allowed = true;
    });

    test('asks for the system, and keeps only what is shown', () async {
      final f = fetchers(() => http.Response(jsonEncode(_prediction), 200));
      final answer = await f.fetch(DataKind.edcasTick, {'systemAddress': _sol});
      expect(
        seen.single.url.toString(),
        'https://edcas.de/api/v1/systems/10477373803/tick-prediction',
      );
      expect(seen.single.headers['User-Agent'], ednaUserAgent);
      expect((answer! as Map).keys, unorderedEquals(edcasTickFields));
    });

    test('too few ticks, or an unknown system, is no error', () async {
      final f = fetchers(() => http.Response('null', 200));
      expect(await f.fetch(DataKind.edcasTick, {'systemAddress': 1}), isNull);
      final unknown = fetchers(() => http.Response('', 404));
      expect(
        await unknown.fetch(DataKind.edcasTick, {'systemAddress': 1}),
        isNull,
      );
    });

    test('other answers are errors', () async {
      final f = fetchers(() => http.Response('<html>', 200));
      await expectLater(
        f.fetch(DataKind.edcasTick, {'systemAddress': 1}),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('after a failure EDCAS is left alone for a while', () async {
      final f = fetchers(() => http.Response('oops', 500));
      await expectLater(
        f.fetch(DataKind.edcasTick, {'systemAddress': 1}),
        throwsA(isA<http.ClientException>()),
      );
      await expectLater(
        f.fetch(DataKind.edcasTick, {'systemAddress': 2}),
        throwsA(isA<RateLimited>()),
      );
      expect(seen, hasLength(1));
    });

    test('nothing is sent while the player has not allowed it', () async {
      allowed = false;
      final f = fetchers(() => http.Response('{}', 200));
      await expectLater(
        f.fetch(DataKind.edcasTick, {'systemAddress': 1}),
        throwsA(isA<StateError>()),
      );
      expect(seen, isEmpty);
    });

    test('only servers ask', () async {
      ExternalAccess.allowed = false;
      final f = fetchers(() => http.Response('{}', 200));
      await expectLater(
        f.fetch(DataKind.edcasTick, {'systemAddress': 1}),
        throwsA(isA<ExternalAccessDenied>()),
      );
      expect(seen, isEmpty);
    });
  });

  test('a system is looked up through RemoteData, and kept', () async {
    final asked = <Map<String, Object?>>[];
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async {
        expect(kind, DataKind.edcasTick);
        asked.add(params);
        return _prediction;
      },
    );
    expect((await fetchEdcasTick(_sol, data: data))!.samples, 15);
    await fetchEdcasTick(_sol, data: data);
    expect(asked, [
      {'systemAddress': _sol},
    ]);
  });

  test('protocol, cache lifetime and service health know EDCAS', () {
    final message = DataRequestMessage('1', DataKind.edcasTick, {'a': 1});
    expect(
      DataRequestMessage.tryDecode(message.encode())!.kind,
      DataKind.edcasTick,
    );
    expect(dataTtl(DataKind.edcasTick), const Duration(minutes: 30));
    expect(ExternalService.ofHost('edcas.de'), ExternalService.edcas);
  });

  group('the local news page', () {
    final jump = <String, dynamic>{
      'timestamp': '2026-12-12T20:00:00Z',
      'event': 'FSDJump',
      'StarSystem': 'Sol',
      'SystemAddress': _sol,
    };

    test('the bulletin keeps the system address', () {
      final t = LocalNewsTracker()..apply(jump);
      expect(t.state.current!.systemAddress, _sol);
      final again = LocalNewsState.tryFromJson(t.state.toJson())!;
      expect(again.current!.systemAddress, _sol);
    });

    Future<void> show(
      final WidgetTester tester,
      final Future<EdcasTick?> Function(int)? ask,
    ) async {
      final t = LocalNewsTracker()..apply(jump);
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LocalNewsView(state: t.state, edcasTick: ask),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows the estimate, saying it is one', (tester) async {
      final asked = <int>[];
      await show(tester, (address) async {
        asked.add(address);
        return EdcasTick.tryFromJson(address, _prediction);
      });
      expect(asked, [_sol]);
      expect(find.byKey(const ValueKey('edcas-tick')), findsOneWidget);
      expect(
        find.textContaining('An estimate by EDCAS, from the 15 ticks'),
        findsOneWidget,
      );
      expect(find.textContaining('± 24 min'), findsOneWidget);
      expect(find.byKey(const ValueKey('edcas-open')), findsOneWidget);
    });

    testWidgets('shows nothing when EDCAS knows too little', (tester) async {
      await show(tester, (_) async => null);
      expect(find.byKey(const ValueKey('edcas-tick')), findsNothing);
      expect(find.byKey(const ValueKey('edcas-error')), findsNothing);
    });

    testWidgets('asks nothing while switched off', (tester) async {
      await show(tester, null);
      expect(find.byKey(const ValueKey('edcas-tick')), findsNothing);
    });
  });
}
