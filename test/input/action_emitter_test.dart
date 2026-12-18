import 'dart:io';

import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter_test/flutter_test.dart';

import 'package:edna/input/action_emitter.dart';
import 'package:edna/input/display_keys.dart';
import 'package:edna/input/game_action.dart';
import 'package:edna/input/input_bindings.dart';

/// Records the keys an emitter wants to press instead of pressing them.
class _KeyPressRecorder {
  final List<String> keys = [];
  Object? error;

  Future<void> press(final String key) async {
    if (error != null) throw error!;
    keys.add(key);
  }
}

class _FakeTransport implements ActionTransport {
  @override
  bool isConnected = true;

  @override
  Listenable? get changes => null;

  final List<GameAction> sent = [];
  Object? error;

  @override
  Future<void> send(final GameAction action) async {
    if (error != null) throw error!;
    if (!isConnected) throw StateError('not connected');
    sent.add(action);
  }
}

/// Bindings of a temporary file, with the given `Root` contents.
Future<InputBindings> _bindings(final String actions) async {
  final directory = Directory.systemTemp.createTempSync('edna_action_emitter');
  addTearDown(() => directory.deleteSync(recursive: true));
  final file = File('${directory.path}/Custom.4.2.binds');
  file.writeAsStringSync(
    '<?xml version="1.0" encoding="UTF-8" ?>\n'
    '<Root PresetName="Custom" MajorVersion="4" MinorVersion="2">\n'
    '$actions\n'
    '</Root>\n',
  );
  final bindings = InputBindings(file: file);
  await bindings.reload();
  return bindings;
}

void main() {
  group('LocalActionEmitter', () {
    test('uses the watched key bindings as source of changes', () {
      final bindings = InputBindings(
        file: File('test/input/testdata/Custom.4.2.binds'),
      );
      addTearDown(bindings.dispose);
      final emitter = LocalActionEmitter(
        bindings,
        pressKey: _KeyPressRecorder().press,
      );

      expect(emitter.changes, same(bindings));
    });

    test('reports that keys cannot be pressed on this platform', () async {
      // E.g. the `uinput` kernel module is not loaded on Linux.
      const keyError = 'Cannot open /dev/uinput.';
      final presses = _KeyPressRecorder();
      final emitter = LocalActionEmitter(
        await _bindings('''
        <LandingGearToggle>
          <Primary Device="Keyboard" Key="Key_T" />
        </LandingGearToggle>
      '''),
        pressKey: presses.press,
        availability: () => keyError,
      );

      expect(emitter.isReady, isFalse);
      expect(emitter.unavailableReason, keyError);
      await expectLater(
        emitter.emit(GameAction.landingGear),
        throwsA(isA<ActionException>()),
      );
      expect(presses.keys, isEmpty);
    });

    test('presses the key of a bound action', () async {
      final presses = _KeyPressRecorder();
      final emitter = LocalActionEmitter(
        await _bindings('''
        <LandingGearToggle>
          <Primary Device="Keyboard" Key="Key_T" />
        </LandingGearToggle>
      '''),
        pressKey: presses.press,
      );

      await emitter.emit(GameAction.landingGear);

      expect(presses.keys, ['Key_T']);
    });

    test('presses the mouse button of an action bound to a mouse', () async {
      final presses = _KeyPressRecorder();
      final emitter = LocalActionEmitter(
        await _bindings('''
        <DeployHardpointToggle>
          <Primary Device="Mouse" Key="Mouse_2" />
        </DeployHardpointToggle>
      '''),
        pressKey: presses.press,
      );

      await emitter.emit(GameAction.hardpoints);

      expect(presses.keys, ['Mouse_2']);
    });

    test('ignores the braces around device names', () async {
      final presses = _KeyPressRecorder();
      final emitter = LocalActionEmitter(
        await _bindings('''
        <LandingGearToggle>
          <Primary Device="{Keyboard}" Key="Key_T" />
        </LandingGearToggle>
        <DeployHardpointToggle>
          <Primary Device="{Throttle}" Key="Thr_X" />
        </DeployHardpointToggle>
      '''),
        pressKey: presses.press,
      );

      await emitter.emit(GameAction.landingGear);

      expect(presses.keys, ['Key_T']);
      expect(emitter.isActionAvailable(GameAction.hardpoints), isFalse);
    });

    test('falls back to the secondary binding', () async {
      final presses = _KeyPressRecorder();
      final emitter = LocalActionEmitter(
        await _bindings('''
        <NightVisionToggle>
          <Primary Device="{NoDevice}" Key="" />
          <Secondary Device="Keyboard" Key="Key_N" />
        </NightVisionToggle>
      '''),
        pressKey: presses.press,
      );

      await emitter.emit(GameAction.nightVision);

      expect(presses.keys, ['Key_N']);
    });

    test('never emits the base key of a combination', () async {
      final presses = _KeyPressRecorder();
      final bindings = await _bindings('''
        <Supercruise>
          <Primary Device="SaitekX52Pro" Key="Joy_8">
            <Modifier Device="Mouse" Key="Mouse_1" />
          </Primary>
          <Secondary Device="Keyboard" Key="Key_J">
            <Modifier Device="Keyboard" Key="Key_LeftShift" />
          </Secondary>
        </Supercruise>
      ''');
      addTearDown(bindings.dispose);
      final emitter = LocalActionEmitter(bindings, pressKey: presses.press);
      expect(emitter.bindingOf(GameAction.supercruise), isNull);
      expect(DisplayKeyFunction.supercruise.assignment(bindings.preset), (
        shortcut: (modifiers: 2, usage: 13),
        label: 'Left Shift + J',
      ));
      await expectLater(
        emitter.emit(GameAction.supercruise),
        throwsA(isA<ActionException>()),
      );
      expect(presses.keys, isEmpty);

      // Changing only the modifier must invalidate the cached preset.
      final file = bindings.file;
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst(
          '<Modifier Device="Keyboard" Key="Key_LeftShift" />',
          '',
        ),
      );
      await bindings.reload();
      expect(DisplayKeyFunction.supercruise.assignment(bindings.preset), (
        shortcut: (modifiers: 0, usage: 13),
        label: 'J',
      ));
      await emitter.emit(GameAction.supercruise);
      expect(presses.keys, ['Key_J']);
    });

    test('display keys pick the first usable keyboard binding only', () async {
      final presses = _KeyPressRecorder();
      final bindings = await _bindings('''
        <LandingGearToggle>
          <Primary Device="Mouse" Key="Mouse_2" />
          <Secondary Device="{Keyboard}" Key="Key_G" />
        </LandingGearToggle>
        <NightVisionToggle>
          <Primary Device="Keyboard" Key="Key_J">
            <Modifier Device="Keyboard" Key="Key_LeftShift" />
          </Primary>
          <Secondary Device="Keyboard" Key="Key_N" />
        </NightVisionToggle>
        <ToggleFlightAssist>
          <Primary Device="Mouse" Key="Mouse_1" />
          <Secondary Device="Keyboard" Key="Key_Unsupported" />
        </ToggleFlightAssist>
      ''');
      addTearDown(bindings.dispose);
      final emitter = LocalActionEmitter(bindings, pressKey: presses.press);
      expect(DisplayKeyFunction.landingGear.assignment(bindings.preset), (
        shortcut: (modifiers: 0, usage: 10),
        label: 'G',
      ));
      expect(DisplayKeyFunction.nightVision.assignment(bindings.preset), (
        shortcut: (modifiers: 2, usage: 13),
        label: 'Left Shift + J',
      ));
      expect(
        DisplayKeyFunction.flightAssist.assignment(bindings.preset).shortcut,
        isNull,
      );
      await emitter.emit(GameAction.landingGear);
      expect(presses.keys, ['Mouse_2']);
    });

    test('knows which actions can be triggered', () async {
      final emitter = LocalActionEmitter(
        await _bindings('''
        <LandingGearToggle>
          <Primary Device="Keyboard" Key="Key_T" />
        </LandingGearToggle>
        <NightVisionToggle>
          <Primary Device="{NoDevice}" Key="" />
        </NightVisionToggle>
        <ToggleCargoScoop>
          <Binding Device="Joystick" Key="Joy_RZAxis" />
        </ToggleCargoScoop>
      '''),
        pressKey: _KeyPressRecorder().press,
      );

      expect(emitter.isActionAvailable(GameAction.landingGear), isTrue);
      expect(emitter.bindingOf(GameAction.landingGear)?.key, 'Key_T');
      expect(emitter.isActionAvailable(GameAction.nightVision), isFalse);
      expect(emitter.bindingOf(GameAction.nightVision), isNull);
      // E.D.N.A. cannot press a joystick axis.
      expect(emitter.isActionAvailable(GameAction.cargoScoop), isFalse);
    });

    test('explains why an action cannot be triggered', () async {
      final emitter = LocalActionEmitter(
        await _bindings('''
        <NightVisionToggle>
          <Primary Device="{NoDevice}" Key="" />
        </NightVisionToggle>
        <ToggleCargoScoop>
          <Primary Device="Joystick" Key="Joy_3" />
        </ToggleCargoScoop>
      '''),
        pressKey: _KeyPressRecorder().press,
      );

      // Not bound at all, not even to something E.D.N.A. cannot press.
      expect(
        () => emitter.emit(GameAction.nightVision),
        throwsA(
          isA<ActionException>().having(
            (error) => error.message,
            'message',
            contains('has no key binding'),
          ),
        ),
      );
      // Bound, but to an input E.D.N.A. does not emulate.
      expect(
        () => emitter.emit(GameAction.cargoScoop),
        throwsA(
          isA<ActionException>().having(
            (error) => error.message,
            'message',
            contains('cannot press'),
          ),
        ),
      );
      // Not even part of these key bindings.
      expect(
        () => emitter.emit(GameAction.supercruise),
        throwsA(
          isA<ActionException>().having(
            (error) => error.message,
            'message',
            contains('is not part of the key bindings'),
          ),
        ),
      );
    });

    test('explains where the key bindings are missing', () async {
      final directory = Directory.systemTemp.createTempSync('edna_no_binds');
      addTearDown(() => directory.deleteSync(recursive: true));
      final bindings = InputBindings(
        file: File('${directory.path}/missing/Custom.4.2.binds'),
        syncDebounce: const Duration(milliseconds: 10),
      );
      addTearDown(bindings.close);
      final emitter = LocalActionEmitter(
        bindings,
        pressKey: _KeyPressRecorder().press,
      );

      await bindings.reload();

      expect(emitter.isReady, isFalse);
      expect(emitter.unavailableReason, contains('are not in'));
    });

    test('wraps a failing key press', () async {
      final presses = _KeyPressRecorder()..error = StateError('no uinput');
      final emitter = LocalActionEmitter(
        await _bindings('''
        <LandingGearToggle>
          <Primary Device="Keyboard" Key="Key_T" />
        </LandingGearToggle>
      '''),
        pressKey: presses.press,
      );

      expect(
        () => emitter.emit(GameAction.landingGear),
        throwsA(
          isA<ActionException>().having(
            (error) => error.message,
            'message',
            contains('Key_T'),
          ),
        ),
      );
    });
  });

  group('RemoteActionEmitter', () {
    test('sends actions to the server', () async {
      final transport = _FakeTransport();
      final emitter = RemoteActionEmitter(transport);

      await emitter.emit(GameAction.supercruise);

      expect(transport.sent, [GameAction.supercruise]);
      expect(emitter.isReady, isTrue);
      expect(emitter.isActionAvailable(GameAction.landingGear), isTrue);
      // The key bindings belong to the server, this instance does not know them.
      expect(emitter.bindingOf(GameAction.supercruise), isNull);
      expect(emitter.unavailableReason, isNull);
    });

    test('explains a missing connection', () async {
      final transport = _FakeTransport()..isConnected = false;
      final emitter = RemoteActionEmitter(transport);

      expect(emitter.isReady, isFalse);
      expect(emitter.unavailableReason, contains('E.D.N.A. server'));
      expect(
        () => emitter.emit(GameAction.supercruise),
        throwsA(
          isA<ActionException>().having(
            (error) => error.message,
            'message',
            contains('E.D.N.A. server'),
          ),
        ),
      );
    });

    test('wraps a failing delivery', () async {
      final transport = _FakeTransport()..error = StateError('closed');
      final emitter = RemoteActionEmitter(transport);

      expect(
        () => emitter.emit(GameAction.supercruise),
        throwsA(
          isA<ActionException>().having(
            (error) => error.message,
            'message',
            contains('Supercruise'),
          ),
        ),
      );
    });
  });

  group('DisabledActionEmitter', () {
    test('explains why there are no actions', () async {
      final emitter = DisabledActionEmitter('No server address configured.');

      expect(emitter.isReady, isFalse);
      expect(emitter.unavailableReason, 'No server address configured.');
      expect(emitter.isActionAvailable(GameAction.landingGear), isFalse);
      expect(emitter.bindingOf(GameAction.landingGear), isNull);
      expect(emitter.changes, isNull);
      expect(
        () => emitter.emit(GameAction.landingGear),
        throwsA(
          isA<ActionException>().having(
            (error) => error.message,
            'message',
            'No server address configured.',
          ),
        ),
      );
    });
  });
}
