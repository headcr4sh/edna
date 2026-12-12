import 'dart:io';

import 'package:edna/input/input_linux.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UinputException', () {
    test('describes what failed', () {
      expect(
        UinputException('open /dev/uinput').toString(),
        'Could not open /dev/uinput',
      );
    });

    test('includes the errno and a hint for known errors', () {
      final error = UinputException(
        'open /dev/uinput',
        errno: 2,
        path: '/dev/uinput',
      );
      expect(error.hint, contains('modprobe uinput'));
      expect(
        error.toString(),
        'Could not open /dev/uinput (/dev/uinput): '
        'errno 2; the uinput kernel module is not available, load it with '
        '`sudo modprobe uinput`',
      );
      expect(
        UinputException('open', errno: 13).hint,
        allOf(contains('udev'), contains('input')),
      );
    });

    test('has no hint for unknown errors', () {
      expect(UinputException('write', errno: 84).hint, isNull);
    });
  });

  group('UinputDevice.open', () {
    test('fails with a UinputException if the device node is missing', () {
      final dir = Directory.systemTemp.createTempSync('edna_uinput');
      addTearDown(() => dir.deleteSync(recursive: true));
      expect(
        () => UinputDevice.open(
          name: 'E.D.N.A. Test Device',
          keyCodes: const <int>[1],
          devicePath: '${dir.path}/uinput',
        ),
        throwsA(isA<UinputException>()),
      );
    });

    test('fails with a UinputException for files which are not uinput', () {
      final dir = Directory.systemTemp.createTempSync('edna_uinput');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/not-uinput')..writeAsStringSync('');
      expect(
        () => UinputDevice.open(
          name: 'E.D.N.A. Test Device',
          keyCodes: const <int>[1],
          devicePath: file.path,
        ),
        throwsA(isA<UinputException>()),
      );
    });
  }, skip: Platform.isLinux ? false : 'uinput is Linux only');
}
