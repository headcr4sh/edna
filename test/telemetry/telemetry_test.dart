import 'dart:convert' show jsonDecode, utf8;
import 'dart:io' show gzip;

import 'package:edna/debug/log_store.dart';
import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/telemetry/telemetry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;

void main() {
  late List<http.Request> requests;
  late int status;
  late Telemetry telemetry;

  Map<String, Object?> body(final http.Request r) =>
      jsonDecode(utf8.decode(gzip.decode(r.bodyBytes))) as Map<String, Object?>;

  /// The attributes of OTLP [json] as a plain map.
  Map<String, Object?> attrs(final Object? json) => {
    for (final a in (json! as List).cast<Map<String, Object?>>())
      a['key']! as String: (a['value']! as Map).values.single,
  };

  setUp(() {
    requests = [];
    status = 200;
    telemetry = Telemetry(
      client: MockClient((final request) async {
        requests.add(request);
        return http.Response('{}', status);
      }),
      state: () => {
        'edna.version': '1.2.3',
        'elite_dangerous.running': true,
        'elite_dangerous.version': '4.1.0.0',
        'elite_dangerous.odyssey': null,
      },
    );
  });

  tearDown(() async {
    telemetry.dispose();
    await LogStore.instance.reset();
  });

  void configure({
    final bool enabled = true,
    final String endpoint = 'http://collector:4318/otlp',
    final String headers = 'Authorization=Bearer%20abc, X-Org = 42',
    final bool logs = true,
    final bool metrics = true,
  }) => telemetry.configure(
    enabled: enabled,
    endpoint: endpoint,
    headers: headers,
    logs: logs,
    metrics: metrics,
  );

  test(
    'sends edna.info with the state, the resource and the headers',
    () async {
      configure(logs: false);
      await pumpEventQueue();

      final request = requests.single;
      expect(request.url.toString(), 'http://collector:4318/otlp/v1/metrics');
      expect(request.headers['Authorization'], 'Bearer abc');
      expect(request.headers['X-Org'], '42');
      expect(request.headers['Content-Encoding'], 'gzip');
      final resource =
          (body(request)['resourceMetrics']! as List).single as Map;
      final resourceAttrs = attrs((resource['resource'] as Map)['attributes']);
      expect(resourceAttrs['service.name'], 'edna');
      expect(resourceAttrs['host.name'], 'edna-test-host');
      final metric =
          (((resource['scopeMetrics'] as List).single as Map)['metrics']
                      as List)
                  .single
              as Map;
      expect(metric['name'], 'edna.info');
      final point =
          ((metric['gauge'] as Map)['dataPoints'] as List).single as Map;
      expect(point['asInt'], '1');
      expect(attrs(point['attributes']), {
        'edna.version': '1.2.3',
        'elite_dangerous.running': true,
        'elite_dangerous.version': '4.1.0.0',
      });
      expect(telemetry.error, isNull);
      expect(telemetry.lastSent, isNotNull);
    },
  );

  test('sends the log in batches; keeps what the endpoint could not take '
      'and drops what it refused', () async {
    configure(metrics: false);
    LogStore.instance
      ..add(LogStream.app, 'Hello', level: LogLevel.warning)
      ..add(LogStream.edsm, 'GET /api', detail: 'headers');

    status = 503;
    await telemetry.sendLogs();
    expect(requests, hasLength(1));
    expect(telemetry.error, 'HTTP 503');

    // Asked again, e.g. after the pause: the same entries, and the one about
    // the failure.
    configure(metrics: false, endpoint: 'http://collector:4318/');
    status = 200;
    await telemetry.sendLogs();
    final sent = requests.last;
    expect(sent.url.path, '/v1/logs');
    final records =
        (((((body(sent)['resourceLogs']! as List).single as Map)['scopeLogs']
                        as List)
                    .single
                as Map)['logRecords']
            as List);
    expect(records.first, containsPair('severityText', 'WARN'));
    expect(records.first, containsPair('severityNumber', 13));
    expect(records.first['body'], {'stringValue': 'Hello'});
    expect(attrs((records[1] as Map)['attributes']), {
      'edna.log.stream': 'edsm',
      'edna.log.detail': 'headers',
    });
    expect(telemetry.error, isNull);

    LogStore.instance.add(LogStream.app, 'Refused');
    status = 400;
    await telemetry.sendLogs();
    status = 200;
    final before = requests.length;
    await telemetry.sendLogs();
    // Dropped: nothing (but the note about the refusal) left to send.
    expect(requests.length, before + 1);
    expect(
      utf8.decode(gzip.decode(requests.last.bodyBytes)),
      isNot(contains('Refused')),
    );
  });

  test('sends nothing while off, or to an address which is none', () async {
    configure(enabled: false);
    LogStore.instance.add(LogStream.app, 'Hello');
    await telemetry.sendLogs();
    await telemetry.sendMetrics();
    expect(requests, isEmpty);
    expect(LogStore.instance.tap, isNull);
    expect(telemetry.endpoint, isNull);

    configure(endpoint: 'collector:4318');
    await pumpEventQueue();
    expect(requests, isEmpty);
    expect(telemetry.error, contains('collector:4318'));
  });

  test('falls back to the environment variables of OpenTelemetry', () async {
    final variables = HostEnvironment.variables;
    addTearDown(() => HostEnvironment.variables = variables);
    HostEnvironment.variables = () => {
      'OTEL_EXPORTER_OTLP_ENDPOINT': 'https://otel.example:4318',
      'OTEL_EXPORTER_OTLP_HEADERS': 'api-key=secret',
      'OTEL_RESOURCE_ATTRIBUTES': 'deployment.environment=home,service.name=x',
      'OTEL_SERVICE_NAME': 'my-edna',
    };
    configure(endpoint: '', headers: '', logs: false);
    await pumpEventQueue();
    final request = requests.single;
    expect(request.url.toString(), 'https://otel.example:4318/v1/metrics');
    expect(request.headers['api-key'], 'secret');
    final resource = (body(request)['resourceMetrics']! as List).single as Map;
    final resourceAttrs = attrs((resource['resource'] as Map)['attributes']);
    expect(resourceAttrs['service.name'], 'my-edna');
    expect(resourceAttrs['deployment.environment'], 'home');
  });

  test('isEndpoint and parseHeaders', () {
    expect(Telemetry.isEndpoint('http://localhost:4318'), isTrue);
    expect(Telemetry.isEndpoint('https://otel.example/base'), isTrue);
    expect(Telemetry.isEndpoint('localhost:4318'), isFalse);
    expect(Telemetry.isEndpoint('ftp://x'), isFalse);
    expect(Telemetry.parseHeaders(''), isEmpty);
    expect(Telemetry.parseHeaders('a=1,b=x%3Dy,broken,=no'), {
      'a': '1',
      'b': 'x=y',
    });
    const headers = {'Authorization': 'Basic a,b=c%20', 'X-Org': '42'};
    expect(Telemetry.parseHeaders(Telemetry.formatHeaders(headers)), headers);
  });
}
