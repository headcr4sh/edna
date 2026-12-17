import 'dart:convert';

import 'package:edna/input/device_lights.dart';
import 'package:edna/input/razer_chroma.dart';
import 'package:edna/input/razer_chroma_sdk.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<String> requests;
  late bool running;

  /// Synapse, as the Chroma SDK's documentation and its clients tell it.
  MockClient synapse() => MockClient((final request) async {
    if (!running) throw http.ClientException('Connection refused');
    final body = request.body.isEmpty ? '' : ' ${request.body}';
    requests.add('${request.method} ${request.url}$body');
    if (request.method == 'POST') {
      return http.Response(
        jsonEncode({'sessionid': 7, 'uri': 'http://localhost:51234/chromasdk'}),
        200,
      );
    }
    return http.Response(jsonEncode({'result': 0}), 200);
  });

  setUp(() {
    requests = [];
    running = true;
  });

  test('opens a session, lights each kind, beats and closes', () {
    fakeAsync((final async) {
      final sdk = RazerChromaSdk(client: synapse());
      List<RazerDevice>? found;
      sdk.devices().then((final d) => found = d);
      async.elapse(const Duration(seconds: 1));
      expect(found!.map((final d) => d.id), [
        'keyboard',
        'mouse',
        'headset',
        'mousepad',
        'keypad',
        'chromalink',
      ]);
      final init = jsonDecode(requests.first.split(' ').skip(2).join(' '));
      expect(init['category'], 'application');
      expect(init['device_supported'], hasLength(6));
      expect(init['author']['contact'], 'https://github.com/headcr4sh/edna');
      requests.clear();

      // Red in blue, green, red order: 0x0000ff.
      sdk.light(found![1], const DeviceLight.static(0xFFFF0000));
      async.flushMicrotasks();
      expect(requests, [
        'PUT http://localhost:51234/chromasdk/mouse '
            '{"effect":"CHROMA_STATIC","param":{"color":255}}',
      ]);
      requests.clear();
      async.elapse(const Duration(seconds: 2));
      expect(requests, [
        'PUT http://localhost:51234/chromasdk/heartbeat',
        'PUT http://localhost:51234/chromasdk/heartbeat',
      ]);
      requests.clear();
      sdk.close();
      async.elapse(const Duration(seconds: 2));
      expect(requests, ['DELETE http://localhost:51234/chromasdk']);
    });
  });

  test('no Synapse, no devices; gone, a new session', () {
    fakeAsync((final async) {
      running = false;
      final sdk = RazerChromaSdk(client: synapse());
      List<RazerDevice>? found = const [];
      sdk.devices().then((final d) => found = d);
      async.flushMicrotasks();
      expect(found, isNull);

      running = true;
      sdk.devices().then((final d) => found = d);
      async.elapse(const Duration(seconds: 1));
      expect(found, hasLength(6));

      // Gone while lighting: failed, and opened again when looked for.
      running = false;
      Object? error;
      sdk
          .light(found!.first, const DeviceLight.static(0))
          .catchError((final Object e) => error = e);
      async.flushMicrotasks();
      expect(error, isA<LightException>());
      requests.clear();
      running = true;
      async.elapse(const Duration(seconds: 3));
      expect(requests, isEmpty);
      sdk.devices();
      async.elapse(const Duration(seconds: 1));
      expect(requests.first, startsWith('POST '));
      sdk.close();
      async.flushMicrotasks();
    });
  });
}
