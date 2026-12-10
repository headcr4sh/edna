import 'dart:io' show SocketException;

import 'package:edna/debug/log_store.dart';
import 'package:edna/debug/logging_client.dart';
import 'package:edna/network/service_health.dart';
import 'package:edna/status/info_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final health = ServiceHealth.instance;
  setUp(() async {
    await LogStore.instance.reset();
    health.clear();
  });
  tearDown(health.clear);

  test('hosts are told apart by service', () {
    expect(
      ExternalService.ofHost('companion.orerve.net'),
      ExternalService.capi,
    );
    expect(
      ExternalService.ofHost('legacy-companion.orerve.net'),
      ExternalService.capi,
    );
    expect(
      ExternalService.ofHost('ed-server-status.orerve.net'),
      ExternalService.edServerStatus,
    );
    expect(
      ExternalService.ofHost('auth.frontierstore.net'),
      ExternalService.frontierLogin,
    );
    expect(ExternalService.ofHost('www.spansh.co.uk'), ExternalService.spansh);
    expect(ExternalService.ofHost('example.org'), isNull);
  });

  test('a failed lookup marks a service until it answers again', () async {
    var down = true;
    final client = LoggingClient(
      MockClient((_) async {
        if (down) throw const SocketException('Failed host lookup');
        return http.Response('{}', 200);
      }),
    );
    final url = Uri.parse('https://companion.orerve.net/profile');
    await expectLater(client.get(url), throwsA(isA<SocketException>()));
    final trouble = health.troubleOf(ExternalService.capi);
    expect(trouble?.reason, contains('Failed host lookup'));

    await expectLater(client.get(url), throwsA(isA<SocketException>()));
    expect(health.troubleOf(ExternalService.capi)!.since, trouble!.since);

    down = false;
    await client.get(url);
    expect(health.troubles, isEmpty);
  });

  test('server errors count, refusals of the request do not', () {
    health.observe('www.edsm.net', status: 503);
    health.observe('inara.cz', status: 400);
    health.observe('eddn.edcd.io', status: 418);
    expect(health.troubles.keys, [ExternalService.edsm, ExternalService.eddn]);
    expect(health.troubleOf(ExternalService.edsm)!.reason, 'HTTP 503');
  });

  test('clients take over what the server tells', () {
    final server = ServiceHealth()..observe('spansh.co.uk', status: 502);
    final client = ServiceHealth()..applyJson(server.toJson());
    expect(client.troubles.keys, [ExternalService.spansh]);
    expect(client.troubleOf(ExternalService.spansh)!.reason, 'HTTP 502');
    client.applyJson(null);
    expect(client.troubles, isEmpty);
  });

  testWidgets('the info page names the services which do not answer', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    health
      ..observe('companion.orerve.net', error: 'Failed host lookup')
      ..observe('spansh.co.uk', status: 503);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: InfoPage())),
    );
    expect(find.text('Frontier Companion API'), findsOneWidget);
    expect(find.byKey(const ValueKey('info-service-troubles')), findsOneWidget);
    expect(find.text('Spansh'), findsOneWidget);
  });
}
