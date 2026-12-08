import 'package:edna/input/linux_key_codes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LinuxKeyCodes.resolve', () {
    test('resolves native Linux key names', () {
      expect(LinuxKeyCodes.resolve('KEY_A'), LinuxKeyCodes.byName['KEY_A']);
      expect(LinuxKeyCodes.resolve('KEY_SPACE'), 57);
      expect(LinuxKeyCodes.resolve('KEY_LEFTCTRL'), 29);
      expect(LinuxKeyCodes.resolve('BTN_LEFT'), 272);
    });

    test('resolves key names case-insensitively', () {
      expect(LinuxKeyCodes.resolve('key_a'), 30);
      expect(LinuxKeyCodes.resolve('Key_A'), 30);
      expect(LinuxKeyCodes.resolve('  KeY_a  '), 30);
      expect(LinuxKeyCodes.resolve('btn_left'), 272);
    });

    test('resolves Elite Dangerous binding names', () {
      expect(LinuxKeyCodes.resolve('Key_Z'), LinuxKeyCodes.resolve('KEY_Z'));
      expect(
        LinuxKeyCodes.resolve('Key_Return'),
        LinuxKeyCodes.resolve('KEY_ENTER'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_LeftShift'),
        LinuxKeyCodes.resolve('KEY_LEFTSHIFT'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_RightControl'),
        LinuxKeyCodes.resolve('KEY_RIGHTCTRL'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_UpArrow'),
        LinuxKeyCodes.resolve('KEY_UP'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_Equals'),
        LinuxKeyCodes.resolve('KEY_EQUAL'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_LeftBracket'),
        LinuxKeyCodes.resolve('KEY_LEFTBRACE'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_Numpad_5'),
        LinuxKeyCodes.resolve('KEY_KP5'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_Numpad_Divide'),
        LinuxKeyCodes.resolve('KEY_KPSLASH'),
      );
      expect(
        LinuxKeyCodes.resolve('Key_PrintScreen'),
        LinuxKeyCodes.resolve('KEY_SYSRQ'),
      );
      expect(
        LinuxKeyCodes.resolve('Mouse_1'),
        LinuxKeyCodes.resolve('BTN_LEFT'),
      );
      expect(
        LinuxKeyCodes.resolve('Mouse_3'),
        LinuxKeyCodes.resolve('BTN_MIDDLE'),
      );
    });

    test('resolves numeric key codes', () {
      expect(LinuxKeyCodes.resolve('30'), 30);
      expect(LinuxKeyCodes.resolve('0x1e'), 30);
      expect(LinuxKeyCodes.resolve('272'), 272);
    });

    test('resolves single letters and digits', () {
      expect(LinuxKeyCodes.resolve('a'), LinuxKeyCodes.resolve('KEY_A'));
      expect(LinuxKeyCodes.resolve('5'), LinuxKeyCodes.resolve('KEY_5'));
      expect(LinuxKeyCodes.resolve('0'), LinuxKeyCodes.resolve('KEY_0'));
    });

    test('resolves names with spaces and dashes', () {
      expect(
        LinuxKeyCodes.resolve('left shift'),
        LinuxKeyCodes.resolve('KEY_LEFTSHIFT'),
      );
      expect(
        LinuxKeyCodes.resolve('Key-Delete'),
        LinuxKeyCodes.resolve('KEY_DELETE'),
      );
    });

    test('returns null for unknown keys', () {
      expect(LinuxKeyCodes.resolve(''), isNull);
      expect(LinuxKeyCodes.resolve('   '), isNull);
      expect(LinuxKeyCodes.resolve('not a key'), isNull);
      expect(LinuxKeyCodes.resolve('Key_'), isNull);
      expect(LinuxKeyCodes.resolve('Pos_Mouse_ZAxis'), isNull);
      expect(LinuxKeyCodes.resolve('{NoDevice}'), isNull);
      // Not a valid key code
      expect(LinuxKeyCodes.resolve('${LinuxKeyCodes.keyCodeMax + 1}'), isNull);
      expect(LinuxKeyCodes.resolve('-42'), isNull);
    });

    test('require throws for unknown keys', () {
      expect(() => LinuxKeyCodes.require('nonsense'), throwsArgumentError);
      expect(LinuxKeyCodes.require('KEY_ESC'), 1);
    });
  });

  group('LinuxKeyCodes', () {
    test('keyboard codes do not contain mouse buttons', () {
      expect(LinuxKeyCodes.keyboardCodes, contains(30)); // KEY_A
      expect(LinuxKeyCodes.keyboardCodes, isNot(contains(272))); // BTN_LEFT
      expect(LinuxKeyCodes.keyboardCodes, isNot(contains(0))); // KEY_RESERVED
      expect(
        LinuxKeyCodes.keyboardCodes.toSet(),
        hasLength(LinuxKeyCodes.keyboardCodes.length),
      );
    });

    test('mouse button codes contain no keyboard keys', () {
      expect(LinuxKeyCodes.mouseButtonCodes, contains(272)); // BTN_LEFT
      expect(LinuxKeyCodes.mouseButtonCodes, isNot(contains(30))); // KEY_A
    });

    test('known codes can be translated back to their name', () {
      expect(LinuxKeyCodes.nameOf(1), 'KEY_ESC');
      expect(LinuxKeyCodes.nameOf(272), 'BTN_LEFT');
      expect(LinuxKeyCodes.nameOf(1000), isNull);
    });

    test('knows which codes are mouse buttons', () {
      expect(LinuxKeyCodes.isMouseButton(272), isTrue);
      expect(LinuxKeyCodes.isMouseButton(30), isFalse);
    });

    test('every name resolves to a code of the table', () {
      for (final entry in LinuxKeyCodes.byName.entries) {
        expect(
          LinuxKeyCodes.resolve(entry.key),
          entry.value,
          reason: entry.key,
        );
      }
    });

    test('every alias resolves to a known key', () {
      for (final entry in LinuxKeyCodes.aliases.entries) {
        expect(
          LinuxKeyCodes.resolve(entry.key),
          entry.value,
          reason: entry.key,
        );
      }
    });

    test('resolves the key names of an Elite Dangerous bindings file', () {
      // The keyboard and mouse keys of a real bindings file, in the spelling
      // used by Elite Dangerous.
      const bindingKeys = <String>[
        'Key_0',
        'Key_1',
        'Key_2',
        'Key_3',
        'Key_4',
        'Key_5',
        'Key_6',
        'Key_7',
        'Key_8',
        'Key_9',
        'Key_A',
        'Key_Apostrophe',
        'Key_B',
        'Key_BackSlash',
        'Key_Backspace',
        'Key_C',
        'Key_D',
        'Key_Delete',
        'Key_DownArrow',
        'Key_E',
        'Key_End',
        'Key_Enter',
        'Key_Equals',
        'Key_F',
        'Key_F1',
        'Key_F12',
        'Key_G',
        'Key_H',
        'Key_Home',
        'Key_Insert',
        'Key_J',
        'Key_L',
        'Key_LeftAlt',
        'Key_LeftArrow',
        'Key_LeftBracket',
        'Key_LeftControl',
        'Key_LeftShift',
        'Key_M',
        'Key_Minus',
        'Key_N',
        'Key_Numpad_0',
        'Key_Numpad_1',
        'Key_Numpad_2',
        'Key_Numpad_3',
        'Key_Numpad_4',
        'Key_Numpad_5',
        'Key_Numpad_6',
        'Key_Numpad_7',
        'Key_Numpad_8',
        'Key_Numpad_9',
        'Key_O',
        'Key_P',
        'Key_PageDown',
        'Key_PageUp',
        'Key_Q',
        'Key_R',
        'Key_RightArrow',
        'Key_RightBracket',
        'Key_S',
        'Key_Slash',
        'Key_Space',
        'Key_Tab',
        'Key_T',
        'Key_U',
        'Key_UpArrow',
        'Key_V',
        'Key_W',
        'Key_X',
        'Key_Y',
        'Key_Z',
        'Mouse_1',
        'Mouse_2',
        'Mouse_3',
      ];
      for (final key in bindingKeys) {
        expect(LinuxKeyCodes.resolve(key), isNotNull, reason: key);
      }
      // Axes cannot be pressed like keys and are not resolved.
      expect(LinuxKeyCodes.resolve('Neg_Mouse_ZAxis'), isNull);
      expect(LinuxKeyCodes.resolve('Pos_Mouse_ZAxis'), isNull);
    });
  });
}
