import 'dart:io';

import 'package:edna/input/input_linux.dart';
import 'package:edna/input/linux_key_codes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Creating a device adds a real keyboard to the session of the machine
  // running the tests, so events are only emitted when explicitly asked for.
  final emitRealEvents = Platform.environment.containsKey('EDNA_TEST_UINPUT');

  // Emitted keys are received by whichever window has the focus, so only a
  // key which is bound to nothing in most desktop environments is used.
  const harmlessKeyCode = 183; // KEY_F13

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
      expect(
        () => UinputDevice.open(
          name: 'E.D.N.A. Test Device',
          keyCodes: const <int>[1],
          devicePath: '/definitely/not/uinput',
        ),
        throwsA(isA<UinputException>()),
      );
    });

    test('fails with a UinputException for files which are not uinput', () {
      expect(
        () => UinputDevice.open(
          name: 'E.D.N.A. Test Device',
          keyCodes: const <int>[1],
          devicePath: '/dev/null',
        ),
        throwsA(isA<UinputException>()),
      );
    });
  }, skip: Platform.isLinux ? false : 'uinput is Linux only');

  group(
    'with real devices',
    () {
      test('reports whether key presses can be emitted', () {
        expect(supported, isTrue);
        // Depends on the kernel module and the permissions of /dev/uinput, so
        // only the shape of the message is checked.
        final error = availabilityError();
        if (error != null) {
          expect(error, contains(uinputDevicePath));
        }
      });

      test('registers a device at the operating system', () async {
        const deviceName = 'E.D.N.A. Test Keyboard';
        expect(LinuxKeyCodes.nameOf(harmlessKeyCode), 'KEY_F13');

        final device = UinputDevice.open(
          name: deviceName,
          keyCodes: const <int>[harmlessKeyCode],
        );
        addTearDown(device.dispose);

        expect(device.isOpen, isTrue);
        await device.ready();
        expect(_sysfsDeviceNames(), contains(deviceName));

        // The kernel drops events with key codes a device does not report, so
        // accepting them proves the layout of the written event structs.
        await device.press(harmlessKeyCode, holdDuration: Duration.zero);
        expect(device.heldKeyCodes, isEmpty);

        device.keyDown(harmlessKeyCode);
        expect(device.heldKeyCodes, contains(harmlessKeyCode));
        device.releaseHeldKeys();
        expect(device.heldKeyCodes, isEmpty);

        expect(() => device.keyDown(30), throwsArgumentError);

        device.dispose();
        expect(device.isOpen, isFalse);
        expect(_sysfsDeviceNames(), isNot(contains(deviceName)));
      });

      test('emits key presses through the shared devices', () async {
        await pressKey('KEY_F13');
        await keyDownCode(harmlessKeyCode);
        expect(keyboardDevice.heldKeyCodes, contains(harmlessKeyCode));
        await keyUpCode(harmlessKeyCode);
        expect(keyboardDevice.heldKeyCodes, isEmpty);
        await releaseAllKeys();

        // The mouse registers its buttons and axes but stays unused, a click
        // would land in whichever window has the focus.
        expect(mouseDevice.isOpen, isTrue);

        closeDevices();
        expect(keyboardDevice.isOpen, isTrue); // created again
        closeDevices();
      });
    },
    skip: emitRealEvents
        ? false
        : 'set EDNA_TEST_UINPUT=1 to use real uinput devices',
  );
}

/// The names of all input devices the kernel currently knows.
Set<String> _sysfsDeviceNames() {
  final names = <String>{};
  for (final entity in Directory(sysInputDevicesPath).listSync()) {
    final name = File('${entity.path}/device/name');
    if (name.existsSync()) {
      names.add(name.readAsStringSync().trim());
    }
  }
  return names;
}
