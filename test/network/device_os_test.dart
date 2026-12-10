import 'package:edna/network/device_os.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/trust.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:edna/secrets/secrets.dart' show Secrets;
import '../secrets/memory_secret_store.dart' show MemorySecretStore;

void main() {
  test('the operating system follows the platform', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(ednaOperatingSystem(), 'linux');
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(ednaOperatingSystem(), 'ios');
    debugDefaultTargetPlatformOverride = null;
    expect(operatingSystemName('macos'), 'macOS');
    expect(operatingSystemName('haiku'), 'haiku');
    expect(normalizeOperatingSystem(' Linux '), 'linux');
    expect(normalizeOperatingSystem('<script>'), isNull);
    expect(normalizeOperatingSystem(42), isNull);
  });

  test('the device name message carries the operating system', () {
    final back = DeviceNameMessage.tryDecode(
      const DeviceNameMessage('Deck', os: 'linux').encode(),
    )!;
    expect(back.name, 'Deck');
    expect(back.os, 'linux');
    // Older versions send no operating system.
    expect(
      DeviceNameMessage.tryDecode(const DeviceNameMessage('Old').encode())!.os,
      isNull,
    );
  });

  test('a paired peer keeps its operating system', () {
    const peer = PairedPeer(
      id: 'a',
      name: 'Deck',
      fingerprint: 'f',
      host: 'h',
      port: 1,
      os: 'linux',
    );
    final back = PairedPeer.tryFromJson(peer.toJson())!;
    expect(back.os, 'linux');
    expect(back.withEndpoint('x', 2).os, 'linux');
    expect(back.withName('Other').os, 'linux');
    final old = PairedPeer.tryFromJson({
      'id': 'a',
      'name': 'n',
      'fingerprint': 'f',
    })!;
    expect(old.os, isNull);
  });

  test(
    'a peer paired by an older version learns the operating system later',
    () async {
      SharedPreferences.setMockInitialValues({});
      final trust = EdnaTrust.separate(
        secrets: Secrets(store: MemorySecretStore()),
      );
      await trust.initialize();
      await trust.rememberServer(
        const PairedPeer(
          id: 's',
          name: 'PC',
          fingerprint: 'fp',
          host: 'h',
          port: 1,
        ),
      );
      await trust.updatePeerName(
        fingerprint: 'fp',
        name: 'PC',
        os: 'windows',
        isClient: false,
      );
      expect(trust.servers.single.os, 'windows');
      expect(trust.servers.single.name, 'PC');
    },
  );
}
