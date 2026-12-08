import 'package:flutter_test/flutter_test.dart';

import 'package:edna/network/mdns_manager.dart' show ednaPreferredPort;
import 'package:edna/settings/settings_page.dart' show parseServerAddress;

void main() {
  test('parseServerAddress uses the default port when none is entered', () {
    expect(parseServerAddress('edna.local'), ('edna.local', ednaPreferredPort));
    expect(parseServerAddress('  192.168.1.10  '), (
      '192.168.1.10',
      ednaPreferredPort,
    ));
  });

  test('parseServerAddress keeps an entered port', () {
    expect(parseServerAddress('edna.local:8080'), ('edna.local', 8080));
    expect(parseServerAddress('10.0.0.5:7501'), ('10.0.0.5', 7501));
  });
}
