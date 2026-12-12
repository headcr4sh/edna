import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:edna/debug/log_store.dart';
import 'package:edna/network/client_versions.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/widgets/update_banner.dart' show UpdateBanner;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The kill switch: which versions may run, and that a switched off one, and
/// a client, sends nothing it must not.
void main() {
  late Directory dir;
  late File file;
  var now = DateTime.utc(2026, 12, 12, 12);
  var asked = 0;

  ClientVersions versions(
    final String version, {
    final Object? answer = const {'minimum': '0.18.0', 'disabled': []},
    final int status = 200,
  }) => ClientVersions(
    version: version,
    file: () => file,
    clock: () => now,
    client: MockClient((final request) async {
      asked++;
      expect(request.url, ExternalAccess.killSwitchUrl);
      return http.Response(jsonEncode(answer), status);
    }),
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna-versions');
    file = File('${dir.path}/client-versions.json');
    now = DateTime.utc(2026, 12, 12, 12);
    asked = 0;
    ExternalAccess.disabled = false;
    ExternalAccess.allowed = true;
  });

  tearDown(() {
    dir.deleteSync(recursive: true);
    ExternalAccess.disabled = false;
    ExternalAccess.allowed = true;
  });

  group('isBlocked', () {
    bool blocked(final String v, final Map<String, dynamic> answer) =>
        ClientVersions.isBlocked(answer, v);

    test('versions below the minimum, by Semantic Versioning', () {
      final answer = {'minimum': '0.20.0', 'disabled': []};
      expect(blocked('0.17.0', answer), isTrue);
      expect(blocked('0.9.0', answer), isTrue);
      expect(blocked('0.20.0-beta.1', answer), isTrue);
      expect(blocked('0.20.0', answer), isFalse);
      expect(blocked('0.100.0', answer), isFalse);
      expect(blocked('1.0.0', answer), isFalse);
    });

    test('versions disabled one by one', () {
      final answer = {
        'minimum': '0.18.0',
        'disabled': ['0.19.1', 'nonsense'],
      };
      expect(blocked('0.19.1', answer), isTrue);
      expect(blocked('0.19.0', answer), isFalse);
      expect(blocked('0.19.2', answer), isFalse);
    });

    test('builds without a version, and answers without a minimum, run', () {
      expect(blocked('undefined', {'minimum': '9.0.0'}), isFalse);
      expect(blocked('0.1.0', {'disabled': []}), isFalse);
      expect(blocked('0.1.0', {'minimum': 'soon'}), isFalse);
    });
  });

  group('newerThan', () {
    String? newer(final String v, final Object? latest) =>
        ClientVersions.newerThan({'latest': latest}, v);

    test('only a later stable version is news', () {
      expect(newer('0.18.0', '0.19.0'), '0.19.0');
      expect(newer('0.18.0', '0.18.1'), '0.18.1');
      expect(newer('0.19.0-beta.1', '0.19.0'), '0.19.0');
      expect(newer('0.18.0', '0.18.0'), isNull);
      expect(newer('0.19.0', '0.18.0'), isNull);
      expect(newer('undefined', '9.0.0'), isNull);
      expect(newer('0.18.0', null), isNull);
      expect(newer('0.18.0', 'soon'), isNull);
    });
  });

  test('the latest version comes with the list, cached as it is', () async {
    final v = versions(
      '0.18.0',
      answer: {'minimum': '0.18.0', 'latest': '0.19.0', 'disabled': []},
    );
    await v.check();
    expect(v.newer.value, '0.19.0');
    expect(v.blocked.value, isFalse);
    expect(asked, 1);
    // Read again from disk, not asked again.
    final again = versions('0.18.0');
    await again.check();
    expect(again.newer.value, '0.19.0');
    expect(asked, 1);
  });

  testWidgets('dismissed, the banner is gone while E.D.N.A. runs', (
    tester,
  ) async {
    var v = ClientVersions(version: '0.18.0', file: () => file);
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: UpdateBanner(versions: v)),
        ),
      );
      await tester.pump();
    }

    final banner = find.byKey(const ValueKey('update-banner'));
    await show();
    expect(banner, findsNothing);

    v.newer.value = '0.19.0';
    await tester.pump();
    expect(banner, findsOneWidget);
    expect(find.textContaining('0.19.0'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('update-dismiss')));
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    // Not on another page of the same run either.
    await show();
    expect(banner, findsNothing);
    // A still newer version is news at once.
    v.newer.value = '0.20.0';
    await tester.pump();
    expect(banner, findsOneWidget);

    // The next start tells again.
    v = ClientVersions(version: '0.18.0', file: () => file)
      ..newer.value = '0.20.0';
    await show();
    expect(banner, findsOneWidget);
  });

  test('a blocked version is switched off and talks to nobody', () async {
    final v = versions('0.17.0');
    await v.check();
    expect(v.blocked.value, isTrue);
    expect(ExternalAccess.disabled, isTrue);
    expect(ExternalAccess.allowed, isFalse);
    expect(
      () => ExternalAccess.check(Uri.https('inara.cz', '/inapi/v1/')),
      throwsA(isA<ExternalAccessDenied>()),
    );
    expect(
      () => ExternalAccess.check(Uri.https('server', '/'), ownServer: true),
      throwsA(isA<ExternalAccessDenied>()),
    );
    // Only the list itself is asked again.
    ExternalAccess.check(ExternalAccess.killSwitchUrl);
  });

  test('an allowed version runs', () async {
    final v = versions('0.18.0');
    await v.check();
    expect(v.blocked.value, isFalse);
    expect(ExternalAccess.disabled, isFalse);
  });

  test('the answer is kept on disk and asked again after 12 hours', () async {
    await versions('0.18.0').check();
    expect(asked, 1);
    expect(jsonDecode(file.readAsStringSync())['minimum'], '0.18.0');

    now = now.add(const Duration(hours: 11, minutes: 59));
    await versions('0.18.0').check();
    expect(asked, 1, reason: 'the kept answer is still fresh');

    now = now.add(const Duration(minutes: 1));
    await versions('0.18.0').check();
    expect(asked, 2);
  });

  test('a kept answer stands while no new one can be had', () async {
    await versions('0.17.0', answer: {'minimum': '0.18.0'}).check();
    ExternalAccess.disabled = false;
    now = now.add(const Duration(days: 2));
    final v = versions('0.17.0', status: 503);
    await v.check();
    expect(asked, 2);
    expect(v.blocked.value, isTrue);
  });

  test('without any answer E.D.N.A. runs', () async {
    final v = versions('0.17.0', status: 404);
    await v.check();
    expect(v.blocked.value, isFalse);
    expect(file.existsSync(), isFalse);
  });

  group('LoggingClient', () {
    late LogStore store;
    late List<Uri> sent;

    LoggingClient client({final bool ownServer = false}) => LoggingClient(
      MockClient((final request) async {
        sent.add(request.url);
        return http.Response('{}', 200);
      }),
      store: store,
      ownServer: ownServer,
    );

    setUp(() {
      store = LogStore.forTesting();
      sent = [];
    });

    test('a client sends to its server and the list, nothing else', () async {
      ExternalAccess.allowed = false;
      await expectLater(
        client().get(Uri.https('inara.cz', '/inapi/v1/')),
        throwsA(isA<ExternalAccessDenied>()),
      );
      await client(ownServer: true).get(Uri.https('server:4711', '/logo'));
      await client().get(ExternalAccess.killSwitchUrl);
      expect(sent, [
        Uri.https('server:4711', '/logo'),
        ExternalAccess.killSwitchUrl,
      ]);
    });

    test('the server and the list are logged as the app', () async {
      await client(ownServer: true).get(Uri.https('server:4711', '/logo'));
      await client().get(ExternalAccess.killSwitchUrl);
      final app = await store.query(LogStream.app);
      expect(app, hasLength(4));
      expect(await store.query(LogStream.other), isEmpty);
    });
  });
}
