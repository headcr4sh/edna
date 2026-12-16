import 'package:edna/input/x52_display.dart';
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records what is sent, and fails when told to.
class _FakeX52 implements X52Device {
  final List<(int, int)> sent = [];
  bool unplugged = false;
  bool closed = false;

  @override
  void command(final int index, final int value) {
    if (unplugged) throw const X52Exception(X52Status.notFound, 'errno 19');
    sent.add((index, value));
  }

  @override
  bool get attached => !unplugged;

  @override
  void close() => closed = true;
}

/// The lines of the display after [sent], without trailing spaces.
List<String> _lines(final List<(int, int)> sent) {
  final lines = ['', '', ''];
  const write = {0xd1: 0, 0xd2: 1, 0xd4: 2};
  for (final (index, value) in sent) {
    final line = write[index & ~0x08];
    if (line == null) continue;
    lines[line] = index & 0x08 != 0
        ? ''
        : lines[line] + String.fromCharCodes([value & 0xff, value >> 8]);
  }
  return [for (final line in lines) line.trimRight()];
}

String _line1(final List<(int, int)> sent) => _lines(sent).first;

/// The lights which are on after [sent], by bit.
Set<int> _lit(final List<(int, int)> sent) {
  final lit = <int>{};
  for (final (index, value) in sent) {
    if (index != 0xb8) continue;
    value & 1 == 1 ? lit.add(value >> 8) : lit.remove(value >> 8);
  }
  return lit;
}

const _red = {0x02, 0x04, 0x06, 0x08, 0x0a, 0x0c, 0x0e, 0x10, 0x12};
final _normal = {for (final bit in _red) bit + 1, 0x01, 0x14};

void main() {
  group('protocol', () {
    test('clears the line, then writes two characters at a time', () {
      expect(x52LineCommands(1, 'Sol'), [
        (0xd9, 0),
        (0xd1, 0x6f53), // 'S', 'o'
        (0xd1, 0x206c), // 'l', padded with a space
      ]);
      expect(x52LineCommands(2, '').single, (0xda, 0));
      expect(x52LineCommands(3, '').single, (0xdc, 0));
      expect(() => x52LineCommands(4, ''), throwsArgumentError);
    });

    test('keeps printable ASCII, 16 characters at most', () {
      expect(x52Text('Lyncis Sector KM-W c1-10'), 'Lyncis Sector...');
      expect(x52Text('Shinrarta Dezhra'), 'Shinrarta Dezhra', reason: 'fits');
      expect(x52Text('< Tranquil Thunder'), '< Tranquil Th...');
      expect(x52Text('Ægir Ü'), '?gir ?');
      expect(x52LineCommands(1, 'x' * 30).length, 1 + 8);
    });

    test('spreads the system over the three lines', () {
      expect(x52Wrap('Sol'), ['Sol', '', '']);
      expect(x52Wrap('Lyncis Sector KM-W c1-10'), [
        'Lyncis Sector',
        'KM-W c1-10',
        '',
      ]);
      expect(x52Wrap('Synuefai XR-H d11-102'), [
        'Synuefai XR-H',
        'd11-102',
        '',
      ]);
      expect(x52Wrap('Hypuae Euq ZL-Y e2-3 Mischief Maker'), [
        'Hypuae Euq ZL-Y',
        'e2-3 Mischief',
        'Maker',
      ]);
      expect(x52Wrap('Blaa Hypai AA-A h0 and a name far too long for it'), [
        'Blaa Hypai AA-A',
        'h0 and a name',
        'far too long...',
      ]);
      expect(x52Wrap('Supercalifragilisticexpialidocious'), [
        'Supercalifragili',
        'sticexpialidocio',
        'us',
      ]);
      expect(x52Wrap(''), ['', '', '']);
    });

    test('lights the buttons green, red or not at all', () {
      expect(_lit(x52LightCommands(X52Lights.normal)), _normal);
      expect(_lit(x52LightCommands(X52Lights.red)), {..._red, 0x01, 0x14});
      expect(_lit(x52LightCommands(X52Lights.off)), isEmpty);
      expect(x52LightCommands(X52Lights.off).first, (0xb8, 0x0100));
    });

    test('lights the display as bright as chosen; it does not flash', () {
      int mfd(final List<(int, int)> sent) =>
          sent.lastWhere((final c) => c.$1 == 0xb1).$2;
      for (final lights in X52Lights.values) {
        expect(mfd(x52LightCommands(lights)), x52MaxBrightness);
        expect(mfd(x52LightCommands(lights, brightness: 40)), 40);
        expect(mfd(x52LightCommands(lights, brightness: 0)), 0);
        expect(mfd(x52LightCommands(lights, brightness: 999)), 128);
      }
    });

    test('lights the buttons in the colours chosen', () {
      const colours = {
        X52Light.a: X52Colour.amber,
        X52Light.d: X52Colour.off,
        X52Light.pov2: X52Colour.red,
        X52Light.fire: X52Colour.off,
      };
      expect(_lit(x52LightCommands(X52Lights.normal, colours: colours)), {
        ..._normal.difference({0x01, 0x07, 0x11}),
        0x02, // A: red and green, amber
        0x10, // POV 2: red
      });
      // Red for the HUD: the fire button stays as chosen.
      expect(_lit(x52LightCommands(X52Lights.red, colours: colours)), {
        ..._red,
        0x14,
      });
      expect(_lit(x52LightCommands(X52Lights.off, colours: colours)), isEmpty);
    });
  });

  group('X52Display', () {
    late _FakeX52 device;
    late ValueNotifier<String?> system;
    late ValueNotifier<bool> danger;
    late ValueNotifier<X52Lights> hud;
    late List<X52Status> opens;

    X52Display display() => X52Display(
      open: () {
        final status = opens.isEmpty ? X52Status.ready : opens.removeAt(0);
        return (
          device: status == X52Status.ready ? device : null,
          status: status,
          detail: status == X52Status.ready ? 'X52 Professional' : null,
        );
      },
      system: () => system.value,
      danger: () => danger.value,
      lights: () => hud.value,
      changes: Listenable.merge([system, danger, hud]),
      retry: const Duration(milliseconds: 10),
      messageFor: Duration.zero,
    );

    setUp(() {
      device = _FakeX52();
      system = ValueNotifier('Diso');
      danger = ValueNotifier(false);
      hud = ValueNotifier(X52Lights.normal);
      opens = [];
    });

    test('greets the commander once, then shows the system', () {
      fakeAsync((final async) {
        final x52 = X52Display(
          open: () => (device: device, status: X52Status.ready, detail: null),
          system: () => system.value,
          danger: () => false,
          lights: () => X52Lights.normal,
          changes: system,
        )..configure(enabled: true);
        final version = _lines(device.sent)[1];
        expect(_lines(device.sent), ['E.D.N.A.', version, '>> o7 CMDR']);
        expect(version, startsWith('v'));
        system.value = 'Lave';
        expect(_line1(device.sent), 'E.D.N.A.');
        async.elapse(const Duration(seconds: 10));
        expect(_lines(device.sent), ['Lave', '', '']);
        x52
          ..configure(enabled: false)
          ..configure(enabled: true);
        expect(_lines(device.sent), ['Lave', '', ''], reason: 'only once');
        x52.configure(enabled: false);
      });
    });

    test('tells of a switch of ships for a while', () {
      fakeAsync((final async) {
        ShipLoadout? ship = const ShipLoadout(
          ship: 'krait_mkii',
          shipId: 7,
          name: 'Tranquil Thunder',
        );
        final x52 = X52Display(
          open: () => (device: device, status: X52Status.ready, detail: null),
          system: () => system.value,
          danger: () => false,
          lights: () => X52Lights.normal,
          ship: () => ship,
          changes: system,
          messageFor: const Duration(seconds: 3),
        )..configure(enabled: true);
        async.elapse(const Duration(seconds: 3));
        expect(_lines(device.sent), ['Diso', '', '']);
        // ShipyardSwap tells only the type; the Loadout after it ID and name.
        ship = const ShipLoadout(ship: 'python', shipId: 9);
        system.value = 'Diso ';
        expect(_lines(device.sent), [
          'SWITCHING SHIP',
          '< Tranquil Th...',
          'Python',
        ]);
        // The ID first, then the name.
        ship = const ShipLoadout(
          ship: 'python',
          shipId: 9,
          ident: 'ED-09',
          name: 'Lucky',
        );
        system.value = 'Diso';
        expect(_lines(device.sent)[2], 'ED-09');
        async.elapse(const Duration(seconds: 3));
        expect(_lines(device.sent), ['Diso', '', '']);
        // A new journal read (another commander): no switch.
        ship = null;
        system.value = 'Lave';
        ship = const ShipLoadout(ship: 'sidewinder', shipId: 1);
        system.value = 'Leesti';
        expect(_lines(device.sent), ['Leesti', '', '']);
        x52.configure(enabled: false);
      });
    });

    test('flashes the buttons red while in danger, then lights them', () {
      fakeAsync((final async) {
        final x52 = display()..configure(enabled: true);
        async.flushTimers(flushPeriodicTimers: false);
        expect(_lit(device.sent), _normal);
        danger.value = true;
        expect(_lit(device.sent), {..._red, 0x01, 0x14});
        async.elapse(const Duration(milliseconds: 500));
        expect(_lit(device.sent), isEmpty);
        async.elapse(const Duration(milliseconds: 500));
        expect(_lit(device.sent), contains(0x02));
        danger.value = false;
        expect(_lit(device.sent), _normal);
        final count = device.sent.length;
        async.elapse(const Duration(seconds: 2));
        expect(device.sent.length, count, reason: 'stopped flashing');
        x52.configure(enabled: false);
      });
    });

    test('lights the buttons for the HUD mode, flashes over it', () {
      fakeAsync((final async) {
        final x52 = display()..configure(enabled: true);
        hud.value = X52Lights.red;
        expect(_lit(device.sent), {..._red, 0x01, 0x14});
        danger.value = true;
        expect(_lit(device.sent), isEmpty, reason: 'red, so dark first');
        async.elapse(const Duration(milliseconds: 500));
        expect(_lit(device.sent), {..._red, 0x01, 0x14});
        danger.value = false;
        expect(_lit(device.sent), {..._red, 0x01, 0x14}, reason: 'combat');
        hud.value = X52Lights.normal;
        expect(_lit(device.sent), _normal, reason: 'analysis');
        hud.value = X52Lights.red;
        x52.configure(enabled: false);
        expect(_lit(device.sent), _normal, reason: 'let go');
      });
    });

    test('lights the buttons as chosen, as after power-on when let go', () {
      final colours = ValueNotifier(<X52Light, X52Colour>{});
      final brightness = ValueNotifier(x52MaxBrightness);
      final x52 = X52Display(
        open: () => (device: device, status: X52Status.ready, detail: null),
        system: () => system.value,
        danger: () => false,
        lights: () => X52Lights.normal,
        colours: () => colours.value,
        brightness: () => brightness.value,
        changes: Listenable.merge([colours, brightness]),
        messageFor: Duration.zero,
      )..configure(enabled: true);
      expect(_lit(device.sent), _normal);
      colours.value = {X52Light.b: X52Colour.red};
      expect(_lit(device.sent), {
        ..._normal.difference({0x05}),
        0x04,
      });
      final count = device.sent.length;
      colours.value = {X52Light.b: X52Colour.red};
      expect(device.sent.length, count, reason: 'lit so already');
      (int, int) display() => device.sent.lastWhere((final c) => c.$1 == 0xb1);
      brightness.value = 0;
      expect(display(), (0xb1, 0), reason: 'the display dark');
      brightness.value = 64;
      expect(display(), (0xb1, 64), reason: 'half as bright');
      expect(device.sent.last, (0xb2, 128), reason: 'the LEDs bright');
      x52.configure(enabled: false);
      expect(_lit(device.sent), _normal);
      expect(device.sent.lastWhere((final c) => c.$1 == 0xb1), (
        0xb1,
        x52MaxBrightness,
      ), reason: 'lit again when let go');
    });

    test('stops flashing when the danger ends unannounced', () {
      fakeAsync((final async) {
        final x52 = display()..configure(enabled: true);
        danger.value = true;
        // Danger over without a word, as when the game stops writing.
        final check = danger;
        danger = ValueNotifier(false);
        async.elapse(const Duration(milliseconds: 500));
        expect(_lit(device.sent), _normal);
        check.dispose();
        x52.configure(enabled: false);
      });
    });

    test('lights the buttons as normal when turned off in danger', () {
      final x52 = display()..configure(enabled: true);
      danger.value = true;
      x52.configure(enabled: false);
      expect(_lit(device.sent), _normal);
      expect(device.closed, isTrue);
    });

    test('shows the current system and follows it', () {
      final x52 = display()..configure(enabled: true);
      expect(x52.status, X52Status.ready);
      expect(x52.detail, 'X52 Professional');
      expect(_line1(device.sent), 'Diso');
      system.value = 'Shinrarta Dezhra';
      expect(_line1(device.sent), 'Shinrarta Dezhra');
      final count = device.sent.length;
      system.value = 'Shinrarta Dezhra';
      expect(device.sent.length, count, reason: 'nothing new to write');
    });

    test('clears line 1 and lets go when turned off', () {
      final x52 = display()..configure(enabled: true);
      x52.configure(enabled: false);
      expect(_line1(device.sent), '');
      expect(device.closed, isTrue);
      expect(x52.status, X52Status.off);
    });

    test('says why there is no display and looks again', () async {
      opens = [X52Status.noAccess, X52Status.notFound];
      final x52 = display()..configure(enabled: true);
      expect(x52.status, X52Status.noAccess);
      await Future<void>.delayed(const Duration(milliseconds: 15));
      expect(x52.status, X52Status.notFound);
      await Future<void>.delayed(const Duration(milliseconds: 15));
      expect(x52.status, X52Status.ready);
      expect(_line1(device.sent), 'Diso');
      x52.configure(enabled: false);
    });

    test('notices it was unplugged while nothing was written', () async {
      final x52 = display()..configure(enabled: true);
      expect(x52.status, X52Status.ready);
      device.unplugged = true;
      opens = [X52Status.notFound];
      await Future<void>.delayed(const Duration(milliseconds: 15));
      expect(x52.status, X52Status.notFound);
      expect(device.closed, isTrue);
      device = _FakeX52();
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(x52.status, X52Status.ready);
      x52.configure(enabled: false);
    });

    test('finds the stick again after it was unplugged', () async {
      final x52 = display()..configure(enabled: true);
      device.unplugged = true;
      opens = [X52Status.notFound];
      system.value = 'Lave';
      expect(x52.status, X52Status.notFound);
      device = _FakeX52();
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(x52.status, X52Status.ready);
      expect(_line1(device.sent), 'Lave');
      x52.configure(enabled: false);
    });
  });
}
