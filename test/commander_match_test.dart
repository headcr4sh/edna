import 'package:edna/commander_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one spelling for a commander, however the name is written', () {
    for (final name in ['Kayahr', 'KAYAHR', ' kayahr ', 'CMDR Kayahr']) {
      expect(commanderKey(name), 'kayahr');
      expect(sameCommander(name, 'Kayahr'), isTrue);
    }
    expect(bareCommanderName('cmdr  Hull Serena'), 'Hull Serena');
    // Part of the name, not a title.
    expect(commanderKey('Cmdrson'), 'cmdrson');
    expect(sameCommander('', ''), isFalse);
    expect(sameCommander(null, 'Kayahr'), isFalse);
  });
}
