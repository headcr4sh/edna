@TestOn('linux')
library;

import 'package:bonsoir_linux/bonsoir_linux.dart';
import 'package:edna/network/network.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // `flutter test` does not run the generated plugin registrant.
  BonsoirLinux.registerWith();

  Future<MdnsService?> waitForService(
    final MdnsManager manager,
    final bool Function(MdnsService service) matches, {
    final Duration timeout = const Duration(seconds: 15),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      for (final service in manager.services) {
        if (matches(service)) {
          return service;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }

  Future<void> startLocalServer(final MdnsManager manager) async {
    await manager.startDiscovery();
    await manager.startAnnouncing(ednaPreferredPort);
    final error = manager.lastError;
    if (error != null &&
        (error.contains('ServiceUnknown') || error.contains('refused'))) {
      markTestSkipped('No Avahi daemon on this machine: $error');
    }
    expect(error, isNull);
    expect(manager.isAnnouncing, isTrue);
  }

  // Regression: announcing used to pass this host's IPv4 address as the
  // mDNS host name, which Avahi's DBus API rejects with
  // org.freedesktop.Avahi.InvalidHostNameError ("Invalid host name").
  test('announcing the local instance succeeds on Avahi', () async {
    final manager = MdnsManager.instance;
    await manager.startAnnouncing(ednaPreferredPort);
    final error = manager.lastError;
    if (error != null &&
        (error.contains('ServiceUnknown') || error.contains('refused'))) {
      markTestSkipped('No Avahi daemon on this machine: $error');
      return;
    }
    expect(error, isNull);
    expect(manager.isAnnouncing, isTrue);
    expect(manager.announcedPort, ednaPreferredPort);
    await manager.stopAnnouncing();
    expect(manager.isAnnouncing, isFalse);
  });

  test('the own announcement keeps its routable address', () async {
    final lanAddresses = await MdnsManager.localHostAddresses();
    final manager = MdnsManager.instance;
    await startLocalServer(manager);
    if (lanAddresses.isEmpty) {
      markTestSkipped('This machine has no routable IPv4 address.');
      return;
    }

    // The watchdog only notices a lost announcement if our own browser sees it.
    final own = await waitForService(
      manager,
      (final s) => s.name == ednaAdvertisedServiceName(),
    );
    expect(
      own,
      isNotNull,
      reason: 'our own announcement never reached our own browser',
    );

    // Avahi reports a service once per interface and `lo` is an interface, so
    // the same announcement is also seen with 127.0.0.1 only. Wait for both
    // records to have arrived and make sure the loop-back one does not win.
    final merged = await waitForService(
      manager,
      (final s) =>
          s.name == ednaAdvertisedServiceName() &&
          s.addresses.any((final a) => a.startsWith('127.')) &&
          s.addresses.any(lanAddresses.contains),
      timeout: const Duration(seconds: 20),
    );
    if (merged == null) {
      markTestSkipped(
        'Avahi did not report our own announcement over the loop-back '
        'interface within 20s.',
      );
      return;
    }
    expect(
      merged.host,
      isIn(lanAddresses),
      reason:
          'a loop-back record replaced the routable address, clients on '
          'other hosts would connect to themselves',
    );

    await manager.stop();
  });
}
