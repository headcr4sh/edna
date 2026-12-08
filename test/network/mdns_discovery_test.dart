@TestOn('linux')
library;

import 'dart:io';

import 'package:bonsoir_linux/bonsoir_linux.dart';
import 'package:edna/network/network.dart';
import 'package:edna/settings/pairing_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// A client looking for servers it has not been paired with yet: with the
/// real responder of this machine and a server published by `avahi-publish`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  BonsoirLinux.registerWith();

  final id = 'probe-${DateTime.now().microsecondsSinceEpoch}';
  Process? publisher;
  String? skip;

  Future<bool> waitFor(final bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (!done() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return done();
  }

  setUpAll(() async {
    try {
      publisher = await Process.start('avahi-publish', [
        '-s',
        'E.D.N.A. discovery probe $id',
        ednaServiceType,
        '7999',
        'id=$id',
        'name=Probe PC',
        'os=windows',
        'version=9.9.9',
      ]);
    } on ProcessException {
      skip = 'No avahi-publish on this machine.';
      return;
    }
    await MdnsManager.instance.startDiscovery();
    if (!MdnsManager.instance.isDiscovering) {
      skip = 'No mDNS discovery here: ${MdnsManager.instance.lastError}';
    }
  });

  tearDownAll(() async {
    publisher?.kill();
    await MdnsManager.instance.stopDiscovery();
  });

  MdnsService? probe() =>
      MdnsManager.instance.services.where((s) => s.serverId == id).firstOrNull;

  test('a new server is discovered with what it announces', () async {
    if (skip != null) return markTestSkipped(skip!);
    expect(await waitFor(() => probe() != null), isTrue);
    final found = probe()!;
    expect(found.port, 7999);
    expect(found.isConnectable, isTrue);
    expect(found.deviceName, 'Probe PC');
    expect(found.displayName, 'Probe PC');
    expect(found.os, 'windows');
    expect(found.version, '9.9.9');
  });

  testWidgets('the preferences offer to pair with it', (tester) async {
    if (skip != null || probe() == null) return markTestSkipped('$skip');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PairedServersList(selectedId: null, onSelected: (_) {}),
          ),
        ),
      ),
    );
    final tile = find.byKey(ValueKey('discovered-$id'));
    expect(tile, findsOneWidget);
    expect(
      find.descendant(of: tile, matching: find.text('Probe PC')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tile, matching: find.textContaining('Windows')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  test('it is gone once it stops announcing', () async {
    if (skip != null || probe() == null) return markTestSkipped('$skip');
    publisher!.kill();
    expect(await waitFor(() => probe() == null), isTrue);
  });
}
