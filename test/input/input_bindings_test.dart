import 'dart:async' show Completer;
import 'dart:io' show Directory, File;

import 'package:edna/input/input_bindings.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

const _sampleBindings = '''
<?xml version="1.0" encoding="UTF-8" ?>
<Root PresetName="Custom" MajorVersion="4" MinorVersion="2">
\t<KeyboardLayout>en-US</KeyboardLayout>
\t<MouseSensitivity Value="1.00000000" />
\t<YawLeftButton>
\t\t<Primary Device="Keyboard" Key="Key_A" />
\t\t<Secondary Device="{NoDevice}" Key="" />
\t</YawLeftButton>
</Root>
''';

File _testdataFile(final String name) =>
    File(path.join(path.current, 'test', 'input', 'testdata', name));

/// Creates a temporary directory containing a `Custom.4.2.binds` file which is
/// removed again after the running test.
File _tempBindingsFile(final String contents) {
  final dir = Directory.systemTemp.createTempSync('edna_input_bindings');
  addTearDown(() {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });
  final file = File(path.join(dir.path, 'Custom.4.2.binds'));
  file.writeAsStringSync(contents);
  return file;
}

void main() {
  group('InputPreset.parse', () {
    late InputPreset preset;

    setUp(
      () => preset = InputPreset.parse(
        _testdataFile('Custom.4.2.binds').readAsStringSync(),
      ),
    );

    test('reads the preset metadata', () {
      expect(preset.name, 'Custom');
      expect(preset.majorVersion, 4);
      expect(preset.minorVersion, 2);
    });

    test('parses keyboard bindings', () {
      final yawLeft = preset['YawLeftButton'];
      expect(yawLeft, isNotNull);
      expect(yawLeft!.kind, InputActionKind.button);
      expect(
        yawLeft.primary,
        const InputBinding(device: 'Keyboard', key: 'Key_A'),
      );
      expect(yawLeft.secondary.isBound, false);
      expect(yawLeft.isBound, true);
      expect(yawLeft.toggleOn, isNull);
      expect(yawLeft.bindings, [
        const InputBinding(device: 'Keyboard', key: 'Key_A'),
      ]);
    });

    test('parses multiple bindings of a single action', () {
      final uiBack = preset['UI_Back']!;
      expect(
        uiBack.primary,
        const InputBinding(device: 'Keyboard', key: 'Key_Backspace'),
      );
      expect(
        uiBack.secondary,
        const InputBinding(device: 'Mouse', key: 'Mouse_2'),
      );
      expect(uiBack.bindings.length, 2);
    });

    test('parses axes', () {
      final throttle = preset['ThrottleAxis']!;
      expect(throttle.kind, InputActionKind.axis);
      expect(
        throttle.primary,
        const InputBinding(device: 'Joystick', key: 'Joy_RZAxis'),
      );
      expect(throttle.inverted, true);
      expect(throttle.deadzone, closeTo(0.05, 0.000001));

      final yaw = preset['YawAxisRaw']!;
      expect(yaw.kind, InputActionKind.axis);
      expect(yaw.isBound, false);
      expect(yaw.inverted, false);
      expect(yaw.deadzone, 0.0);
    });

    test('parses the toggle state of toggleable actions', () {
      expect(preset['HeadLookToggle']!.toggleOn, true);
      expect(preset['ToggleFlightAssist']!.toggleOn, false);
      expect(preset['PrimaryFire']!.toggleOn, isNull);
      expect(preset['ToggleCargoScoop']!.toggleOn, true);
    });

    test('recognizes unbound actions', () {
      expect(preset['LandingGearDeploy']!.isBound, false);
      expect(
        preset['LandingGearDeploy']!.primary,
        const InputBinding.unbound(),
      );
    });

    test('parses settings', () {
      expect(preset.settings['MouseSensitivity'], '1.00000000');
      expect(preset.settings['KeyboardLayout'], 'en-US');
    });

    test('splits actions into buttons and axes', () {
      expect(
        preset.buttons.every((action) => action.kind == InputActionKind.button),
        true,
      );
      expect(
        preset.axes.every((action) => action.kind == InputActionKind.axis),
        true,
      );
      expect(preset.buttons.length + preset.axes.length, preset.actions.length);
    });

    test('lists bound actions and performs reverse lookups', () {
      expect(
        preset.boundActions.map((action) => action.name),
        containsAll(<String>['YawLeftButton', 'PrimaryFire', 'ThrottleAxis']),
      );
      expect(
        preset.boundActions.map((action) => action.name),
        isNot(contains('LandingGearDeploy')),
      );
      expect(
        preset
            .actionsBoundTo(
              const InputBinding(device: 'Keyboard', key: 'Key_A'),
            )
            .map((action) => action.name),
        ['YawLeftButton'],
      );
    });

    test('nothing ends up in unsupportedEntries', () {
      expect(preset.unsupportedEntries, isEmpty);
    });

    test('tolerates a byte order mark', () {
      final withBom = InputPreset.parse(
        '\u{FEFF}${_testdataFile('Custom.4.2.binds').readAsStringSync()}',
      );
      expect(withBom, preset);
    });

    test('rejects garbage', () {
      expect(
        () => InputPreset.parse('this is not xml at all'),
        throwsFormatException,
      );
    });

    test('rejects foreign xml documents', () {
      expect(
        () => InputPreset.parse('<Something><Foo /></Something>'),
        throwsFormatException,
      );
    });
  });

  group('InputBindings', () {
    test('reads the bindings file on reload and notifies listeners', () async {
      var notifications = 0;
      final bindings = InputBindings(
        file: _tempBindingsFile(_sampleBindings),
        syncDebounce: const Duration(milliseconds: 10),
      );
      addTearDown(bindings.close);
      bindings.addListener(() => notifications++);

      await bindings.reload();

      expect(bindings.isAvailable, true);
      expect(bindings.preset?.name, 'Custom');
      expect(bindings.action('YawLeftButton')?.primary.key, 'Key_A');
      expect(bindings.boundActions.map((action) => action.name), [
        'YawLeftButton',
      ]);
      expect(bindings.lastSynchronized, isNotNull);
      expect(notifications, 1);
    });

    test('does not notify listeners if nothing changed', () async {
      final file = _tempBindingsFile(_sampleBindings);
      final bindings = InputBindings(
        file: file,
        syncDebounce: const Duration(milliseconds: 10),
      );
      addTearDown(bindings.close);

      await bindings.reload();
      var notifications = 0;
      bindings.addListener(() => notifications++);

      await bindings.reload();

      expect(notifications, 0);
    });

    test('synchronizes state when the file changes on disk', () async {
      final file = _tempBindingsFile(_sampleBindings);
      final bindings = InputBindings(
        file: file,
        syncDebounce: const Duration(milliseconds: 20),
      );
      addTearDown(bindings.close);

      final reloaded = Completer<void>();
      bindings.addListener(() {
        if (bindings.action('LandingGearDeploy')?.primary.key == 'Key_G' &&
            !reloaded.isCompleted) {
          reloaded.complete();
        }
      });

      // Simulate how Elite Dangerous saves the file: replace it completely.
      final replacement =
          File(
            path.join(path.dirname(file.path), 'replacement.binds'),
          )..writeAsStringSync(
            _sampleBindings.replaceFirst(
              '</Root>',
              '\t<LandingGearDeploy>\n\t\t<Primary Device="Keyboard" Key="Key_G" />\n\t\t<Secondary Device="{NoDevice}" Key="" />\n\t</LandingGearDeploy>\n</Root>\n',
            ),
          );
      replacement.renameSync(file.path);

      await reloaded.future.timeout(const Duration(seconds: 10));

      expect(
        bindings.action('LandingGearDeploy')?.primary,
        const InputBinding(device: 'Keyboard', key: 'Key_G'),
      );
      expect(bindings.action('YawLeftButton')?.primary.key, 'Key_A');
    });

    test('keeps the last known state if the file is malformed', () async {
      final file = _tempBindingsFile(_sampleBindings);
      final bindings = InputBindings(
        file: file,
        syncDebounce: const Duration(milliseconds: 10),
      );
      addTearDown(bindings.close);

      await bindings.reload();
      expect(bindings.preset?.name, 'Custom');
      expect(bindings.lastError, isNull);

      file.writeAsStringSync(
        '<Root PresetName="Broken" MajorVersion="4" MinorVersion="2"',
      );
      await bindings.reload();

      expect(bindings.preset?.name, 'Custom');
      // The reason is told to the user, see `LocalActionEmitter`.
      expect(bindings.lastError, isA<FormatException>());
    });

    test('reports no bindings if the file disappears', () async {
      final file = _tempBindingsFile(_sampleBindings);
      final bindings = InputBindings(
        file: file,
        syncDebounce: const Duration(milliseconds: 10),
      );
      addTearDown(bindings.close);

      await bindings.reload();
      expect(bindings.isAvailable, true);

      file.deleteSync();
      await bindings.reload();

      expect(bindings.isAvailable, false);
      expect(bindings.preset, isNull);
    });

    test('works with a non-existing file', () async {
      final dir = Directory.systemTemp.createTempSync('edna_input_bindings');
      addTearDown(() => dir.deleteSync(recursive: true));
      final bindings = InputBindings(
        file: File(path.join(dir.path, 'Custom.4.2.binds')),
        syncDebounce: const Duration(milliseconds: 10),
      );
      addTearDown(bindings.close);

      await bindings.reload();

      expect(bindings.isAvailable, false);
      expect(bindings.preset, isNull);
      // A missing file is not an error, it just means that no keys are bound.
      expect(bindings.lastError, isNull);
    });
  });

  group('InputBinding', () {
    test('is unbound by default', () {
      expect(const InputBinding().isBound, false);
      expect(const InputBinding.unbound().isBound, false);
      expect(const InputBinding.unbound().toString(), 'unbound');
    });

    test('is bound if device and key are set', () {
      const binding = InputBinding(device: 'Keyboard', key: 'Key_A');
      expect(binding.isBound, true);
      expect(binding.toString(), 'Keyboard:Key_A');
      expect(binding, const InputBinding(device: 'Keyboard', key: 'Key_A'));
      expect(
        binding,
        isNot(const InputBinding(device: 'Keyboard', key: 'Key_B')),
      );
    });
  });
}
