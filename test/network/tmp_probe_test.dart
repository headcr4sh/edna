library;

import 'package:bonsoir/bonsoir.dart';
import 'package:bonsoir_linux/bonsoir_linux.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  BonsoirLinux.registerWith();
  test('probe', () async {
    final service = BonsoirService(
      name: 'E.D.N.A. on battlebook.hq.cathive.com',
      type: '_edna._tcp',
      port: 7500,
      attributes: const {'lib': 'bonsoir', 'app': 'edna'},
    );
    final broadcast = BonsoirBroadcast(service: service);
    await broadcast.initialize();
    await broadcast.start();

    final discovery = BonsoirDiscovery(type: '_edna._tcp');
    final seen = <String>{};
    await discovery.initialize();
    discovery.eventStream!.listen((event) {
      final s = event.service;
      if (s == null) return;
      print(
        'EVENT ${event.runtimeType} ${s.hostAddresses} ${s.hostname} '
        'attrs=${s.attributes}',
      );
      seen.addAll(s.hostAddresses);
    });
    await discovery.start();

    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      final resolver = discovery.serviceResolver;
      if (resolver != null) {
        try {
          await service.resolve(resolver);
          print('--- re-resolve #$i issued');
        } catch (e) {
          print('--- re-resolve failed: $e');
        }
      }
    }
    print('ALL ADDRESSES SEEN: $seen');
    await discovery.stop();
    await broadcast.stop();
  });
}
