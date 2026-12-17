import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/spansh_star_class.dart';
import 'package:edna/galaxy_map/star_buffer.dart';
import 'package:edna/system_map/system_body.dart' show starClassName;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Spansh main stars use journal classes and map colours', () {
    for (final code in [
      'G',
      'M',
      'T',
      'TTS',
      'AeBe',
      'DA',
      'N',
      'H',
      'M_RedGiant',
      'K_OrangeGiant',
      'WNC',
      'MS',
      'S',
    ]) {
      expect(spanshStarClass(starClassName(code)), code);
    }
    expect(spanshStarClass('M (Red super giant) Star'), 'M_RedSuperGiant');
    expect(spanshStarClass('Wolf-Rayet NC Star'), 'WNC');
    expect(spanshStarClass('White Dwarf (DAZ) Star'), 'DAZ');
    expect(starColor(spanshStarClass('MS-type Star')), starColor('MS'));
    final giant = spanshStarClass('K (Yellow-Orange giant) Star');
    expect(isScoopableStarClass(giant), isTrue);
    expect(isScoopableStarClass(spanshStarClass('Herbig Ae/Be Star')), isFalse);
  });

  test('nonstellar, missing and unrecognised values leave the class open', () {
    for (final value in [null, 1, '', 'Class V gas giant', 'Unknown Star']) {
      expect(spanshStarClass(value), isNull);
    }
  });
}
