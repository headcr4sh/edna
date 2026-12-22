import 'package:edna/input/x52_display.dart';
import 'package:edna/l10n/dates.dart' show TimeDisplay;
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/exploration/hyperspace_leg.dart' show HyperspaceLeg;
import 'package:edna/station/landing_pad.dart';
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

const LandingPadAssignment landingPadAssignment = (
  station: 'Jameson Memorial',
  stationType: 'Orbis',
  pad: 13,
  position: (clock: 9, distance: PadDistance.mid),
  grantedAt: null,
);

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
      expect(x52Text('Lyncis Sector KM-W c1-10'), 'Lyncis Sector K→');
      expect(x52Text('Shinrarta Dezhra'), 'Shinrarta Dezhra', reason: 'fits');
      expect(x52Text('< Tranquil Thunder'), '< Tranquil Thun→');
      expect(x52Text('Ægir Ü'), '?gir ?');
      // The display's arrows; it has no tilde.
      expect(x52Text('R←→G ~'), 'R←→G ?');
      expect(_lines(x52LineCommands(2, 'R←→G'))[1], 'R\x7f\x7eG');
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
        'far too long for it',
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

    test('button commands leave the display backlight alone', () {
      for (final lights in X52Lights.values) {
        final commands = x52LightCommands(lights);
        expect(commands.any((c) => c.$1 == 0xb1), isFalse);
        expect(commands.last, (0xb2, x52MaxBrightness));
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

  group('x52ClockCommands', () {
    test('the game time: UTC and the year of the game', () {
      expect(
        x52ClockCommands(DateTime.utc(2026, 12, 17, 22, 5), TimeDisplay.game),
        [
          (0xc0, 0x8000 | 22 << 8 | 5), // 22:05, 24 hours
          (0xc1, 0x8000), // clocks 2 and 3: the same time
          (0xc2, 0x8000),
          (0xc4, 12 << 8 | 17), // 17 December
          (0xc8, 12), // 3312
        ],
      );
    });

    test('the device time: its zone and year', () {
      final t = DateTime(2026, 3, 4, 9, 30);
      expect(x52ClockCommands(t, TimeDisplay.local), [
        (0xc0, 0x8000 | 9 << 8 | 30),
        (0xc1, 0x8000),
        (0xc2, 0x8000),
        (0xc4, 3 << 8 | 4),
        (0xc8, 26),
      ]);
    });
  });

  group('X52Display', () {
    late _FakeX52 device;
    late ValueNotifier<String?> system;
    late ValueNotifier<bool> danger;
    late ValueNotifier<int> timeout;
    late ValueNotifier<int> brightness;
    late List<X52Status> opens;

    List<int> backlight() => [
      for (final (index, value) in device.sent)
        if (index == 0xb1) value,
    ];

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
      brightness: () => brightness.value,
      backlightTimeout: () => timeout.value,
      changes: Listenable.merge([system, danger, brightness, timeout]),
      retry: const Duration(milliseconds: 10),
      messageFor: Duration.zero,
    );

    setUp(() {
      device = _FakeX52();
      system = ValueNotifier('Diso');
      danger = ValueNotifier(false);
      timeout = ValueNotifier(0);
      brightness = ValueNotifier(x52MaxBrightness);
      opens = [];
    });

    test('greets the commander once, then shows the system', () {
      fakeAsync((final async) {
        final x52 = X52Display(
          open: () => (device: device, status: X52Status.ready, detail: null),
          system: () => system.value,
          danger: () => false,
          backlightTimeout: () => 3,
          changes: system,
        )..configure(enabled: true);
        final version = _lines(device.sent)[1];
        expect(_lines(device.sent), ['E.D.N.A.', version, '>> o7 CMDR']);
        expect(version, startsWith('v'));
        async.elapse(const Duration(seconds: 3));
        expect(backlight().last, 0);
        system.value = 'Lave';
        expect(_line1(device.sent), 'E.D.N.A.');
        expect(backlight().last, 0, reason: 'the greeting is still showing');
        async.elapse(const Duration(seconds: 7));
        expect(_lines(device.sent), ['Lave', '', '']);
        expect(backlight().last, x52MaxBrightness);
        x52
          ..configure(enabled: false)
          ..configure(enabled: true);
        expect(_lines(device.sent), ['Lave', '', ''], reason: 'only once');
        x52.configure(enabled: false);
      });
    });

    test('shows the jump, the docking with its countdown, the station', () {
      fakeAsync((final async) {
        final granted = DateTime.utc(2026, 12, 18, 12);
        final clock = async.getClock(granted);
        final docking = ValueNotifier<LandingPadAssignment?>(null);
        final gear = ValueNotifier(false);
        final autodocking = ValueNotifier(false);
        final jump = ValueNotifier<HyperspaceLeg?>(null);
        final station = ValueNotifier<String?>(null);
        final x52 = X52Display(
          open: () => (device: device, status: X52Status.ready, detail: null),
          system: () => system.value,
          danger: () => false,
          docking: () => docking.value,
          autodocking: () => autodocking.value,
          landingGearDown: () => gear.value,
          jumpingTo: () => jump.value,
          dockedAt: () => station.value,
          now: clock.now,
          changes: Listenable.merge([
            system,
            docking,
            autodocking,
            gear,
            jump,
            station,
          ]),
          messageFor: Duration.zero,
        )..configure(enabled: true);
        expect(_lines(device.sent), ['Diso', '', '']);
        final timers = async.periodicTimerCount;
        jump.value = HyperspaceLeg(
          destination: 'Shinrarta Dezhra',
          startedAt: granted,
        );
        expect(_lines(device.sent), ['Jump in 5s', 'Shinrarta Dezhra', '']);
        async.elapse(const Duration(seconds: 4));
        expect(_line1(device.sent), 'Jump in 1s');
        async.elapse(const Duration(seconds: 1));
        expect(_line1(device.sent), 'Jumping: ETA 13s');
        async.elapse(const Duration(seconds: 12));
        expect(_line1(device.sent), 'Jumping: ETA 1s');
        async.elapse(const Duration(seconds: 1));
        expect(_line1(device.sent), 'Jumping');
        jump.value = null;
        system.value = 'Shinrarta Dezhra';
        docking.value = (
          station: 'Jameson Memorial',
          stationType: 'Orbis',
          pad: 13,
          position: (clock: 9, distance: PadDistance.mid),
          grantedAt: clock.now(),
        );
        expect(_lines(device.sent), [
          '!LANDING GEAR!',
          'Pad #13   [R\x7f\x7eG]',
          "9 o'clock mid",
        ]);
        async.elapse(const Duration(seconds: 1));
        expect(_line1(device.sent), '> DOCKING  09:59');
        gear.value = true;
        async.elapse(const Duration(seconds: 1));
        expect(_line1(device.sent), '> DOCKING  09:58');
        async.elapse(const Duration(seconds: 1));
        expect(_line1(device.sent), '> DOCKING  09:57');
        gear.value = false;
        autodocking.value = true;
        expect(_line1(device.sent), '> AUTODOCK 09:57');
        async.elapse(const Duration(seconds: 1));
        expect(_line1(device.sent), '> AUTODOCK 09:56');
        docking.value = null;
        station.value = 'Jameson Memorial';
        expect(_lines(device.sent), ['Jameson Memorial', '', '']);
        station.value = null;
        expect(_lines(device.sent), ['Shinrarta Dezhra', '', '']);
        // No countdown left running.
        expect(async.periodicTimerCount, timers);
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
          '< Tranquil Thun\x7e',
          'Python',
        ]);
        async.elapse(const Duration(milliseconds: 500));
        expect(_lines(device.sent)[1], '\x7fTranquil Thund\x7e');
        // The ID first, then the name.
        ship = const ShipLoadout(
          ship: 'python',
          shipId: 9,
          ident: 'ED-09',
          name: 'Lucky',
        );
        system.value = 'Diso';
        expect(_lines(device.sent)[2], 'ED-09');
        expect(_lines(device.sent)[1], '\x7fTranquil Thund\x7e');
        async.elapse(const Duration(milliseconds: 2500));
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
        async.elapse(const Duration(seconds: 1));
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

    test('sets the clock as E.D.N.A. tells the time, every minute', () {
      fakeAsync((final async) {
        var now = DateTime.utc(2026, 12, 17, 22, 5, 30);
        final time = ValueNotifier(TimeDisplay.game);
        List<int> clock() => [
          for (final (index, value) in device.sent)
            if (index == 0xc0) value,
        ];
        final x52 = X52Display(
          open: () => (device: device, status: X52Status.ready, detail: null),
          system: () => system.value,
          danger: () => false,
          timeDisplay: () => time.value,
          now: () => now,
          changes: time,
          messageFor: Duration.zero,
        )..configure(enabled: true);
        expect(clock(), [0x8000 | 22 << 8 | 5]);
        expect(device.sent, contains((0xc8, 12)));
        now = DateTime.utc(2026, 12, 17, 22, 6);
        async.elapse(const Duration(seconds: 30));
        expect(clock().last, 0x8000 | 22 << 8 | 6, reason: 'the next minute');
        final sent = clock().length;
        async.elapse(const Duration(seconds: 59));
        expect(clock(), hasLength(sent), reason: 'only when it changes');
        time.value = TimeDisplay.local;
        final local = now.toLocal();
        expect(clock().last, 0x8000 | local.hour << 8 | local.minute);
        expect(device.sent.last, (0xc8, local.year % 100));
        x52.configure(enabled: false);
      });
    });

    test('the pinkie switch holds Shift and lights SHIFT', () {
      fakeAsync((final async) {
        final shift = ValueNotifier(false);
        final keys = <bool>[];
        List<int> indicator() => [
          for (final (index, value) in device.sent)
            if (index == 0xfd) value,
        ];
        final x52 = X52Display(
          open: () => (device: device, status: X52Status.ready, detail: null),
          system: () => system.value,
          danger: () => false,
          shift: () => shift.value,
          shiftKey: keys.add,
          changes: shift,
          messageFor: Duration.zero,
        )..configure(enabled: true);
        expect(keys, isEmpty);
        expect(indicator(), [0x50]);
        shift.value = true;
        expect(keys, [true]);
        expect(indicator().last, 0x51);
        shift.value = false;
        expect(keys, [true, false]);
        expect(indicator().last, 0x50);
        shift.value = true;
        // Let go of the stick while held: Shift is not left down.
        x52.configure(enabled: false);
        expect(keys.last, isFalse);
        expect(indicator().last, 0x50);
      });
    });

    test('lights the buttons in their colours, flashes over them', () {
      fakeAsync((final async) {
        final x52 = display()..configure(enabled: true);
        expect(_lit(device.sent), _normal);
        danger.value = true;
        expect(_lit(device.sent), {..._red, 0x01, 0x14});
        async.elapse(const Duration(milliseconds: 500));
        expect(_lit(device.sent), isEmpty, reason: 'red, then dark');
        danger.value = false;
        expect(_lit(device.sent), _normal, reason: 'the danger is over');
        x52.configure(enabled: false);
        expect(_lit(device.sent), _normal, reason: 'let go');
      });
    });

    test('keeps the chosen LED colours and brightness on release', () {
      final colours = ValueNotifier(<X52Light, X52Colour>{});
      final brightness = ValueNotifier(x52MaxBrightness);
      final x52 = X52Display(
        open: () => (device: device, status: X52Status.ready, detail: null),
        system: () => system.value,
        danger: () => false,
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
      final before = device.sent.length;
      x52.configure(enabled: false);
      expect(device.sent.skip(before), [(0xd9, 0)], reason: 'clear text only');
      expect(display(), (0xb1, 64));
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

    test('stops flashing in place when turned off in danger', () {
      fakeAsync((async) {
        timeout.value = 2;
        final x52 = display()..configure(enabled: true);
        danger.value = true;
        final before = device.sent.length;
        x52.configure(enabled: false);
        async.elapse(const Duration(seconds: 5));
        expect(device.sent.skip(before), [(0xd9, 0), (0xb1, 0)]);
        expect(_lit(device.sent), {..._red, 0x01, 0x14});
        expect(device.closed, isTrue);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('only changes to visible text wake or extend the backlight', () {
      fakeAsync((async) {
        timeout.value = 3;
        brightness.value = 64;
        final x52 = display()..configure(enabled: true);
        expect(backlight(), [64]);
        async.elapse(const Duration(seconds: 2));
        system.value = 'Lyncis Sector KM-W c1-10';
        async.elapse(const Duration(seconds: 2));
        system.value = '  Lyncis Sector   KM-W c1-10 ';
        danger.value = true;
        async.elapse(const Duration(milliseconds: 999));
        expect(backlight(), [64]);
        async.elapse(const Duration(milliseconds: 1));
        expect(backlight(), [64, 0]);
        async.elapse(const Duration(seconds: 2));
        danger.value = false;
        brightness.value = 80;
        expect(backlight(), [64, 0], reason: 'still asleep');
        system.value = 'Lyncis Sector KM-W c1-11';
        expect(backlight(), [64, 0, 80], reason: 'only line two changed');
        async.elapse(const Duration(seconds: 3));
        expect(backlight(), [64, 0, 80, 0]);
        expect(_lines(device.sent), ['Lyncis Sector', 'KM-W c1-11', '']);
        x52.configure(enabled: false);
      });
    });

    test(
      'scrolls long line text twice a second without waking the backlight',
      () {
        fakeAsync((async) {
          timeout.value = 3;
          system.value = 'Planetary Construction Site: Ian Bell Institute';
          final x52 = display()..configure(enabled: true);
          String lastLine() => _lines(device.sent).last;

          expect(_lines(device.sent), [
            'Planetary',
            'Construction',
            'Site: Ian Bell \x7e',
          ]);
          async.elapse(const Duration(milliseconds: 499));
          expect(lastLine(), 'Site: Ian Bell \x7e');
          async.elapse(const Duration(milliseconds: 1));
          expect(lastLine(), '\x7fte: Ian Bell I\x7e');
          danger.value = true;
          async.elapse(const Duration(milliseconds: 3500));
          expect(lastLine(), '\x7f Bell Institute');
          expect(backlight(), [x52MaxBrightness, 0]);
          async.elapse(const Duration(milliseconds: 500));
          expect(lastLine(), '\x7fn Bell Institu\x7e');
          async.elapse(const Duration(milliseconds: 3500));
          expect(lastLine(), 'Site: Ian Bell \x7e');

          system.value = 'Planetary Construction Site: Ian Bell Engineering';
          expect(backlight().last, x52MaxBrightness);
          async.elapse(const Duration(seconds: 5));
          expect(lastLine(), '\x7fell Engineering');
          system.value = 'Sol';
          async.elapse(const Duration(seconds: 2));
          expect(_lines(device.sent), ['Sol', '', '']);
          x52.configure(enabled: false);
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('zero keeps the MFD on and cancels a running timeout', () {
      fakeAsync((async) {
        brightness.value = 999;
        final x52 = display()..configure(enabled: true);
        async.elapse(const Duration(seconds: 10));
        expect(backlight(), [x52MaxBrightness]);
        timeout.value = 2;
        async.elapse(const Duration(seconds: 1));
        timeout.value = 0;
        async.elapse(const Duration(seconds: 5));
        expect(backlight(), [x52MaxBrightness]);
        timeout.value = 1;
        async.elapse(const Duration(seconds: 1));
        expect(backlight().last, 0);
        timeout.value = 0;
        expect(backlight().last, x52MaxBrightness);
        brightness.value = 0;
        system.value = 'Sol';
        expect(backlight().last, 0, reason: 'respect zero brightness');
        x52.configure(enabled: false);
      });
    });

    test('a reconnected display gets its own countdown', () {
      fakeAsync((async) {
        timeout.value = 2;
        final x52 = display()..configure(enabled: true);
        async.elapse(const Duration(seconds: 1));
        device.unplugged = true;
        async.elapse(const Duration(milliseconds: 10));
        expect(x52.status, X52Status.notFound);
        device = _FakeX52();
        async.elapse(const Duration(milliseconds: 10));
        expect(x52.status, X52Status.ready);
        async.elapse(const Duration(seconds: 1));
        expect(backlight(), [x52MaxBrightness]);
        async.elapse(const Duration(seconds: 1));
        expect(backlight(), [x52MaxBrightness, 0]);
        x52.configure(enabled: false);
      });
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

  test('a notice shows for its time, before all else', () {
    fakeAsync((final async) {
      final device = _FakeX52();
      final x52 = X52Display(
        open: () => (device: device, status: X52Status.ready, detail: null),
        system: () => 'Sol',
        danger: () => false,
        docking: () => landingPadAssignment,
        autodocking: () => false,
        landingGearDown: () => true,
        jumpingTo: () => null,
        dockedAt: () => null,
        ship: () => null,
        changes: ValueNotifier(0),
        messageFor: Duration.zero,
      );
      // Nowhere to show it: forgotten.
      x52.notice(['EARLY']);
      x52.configure(enabled: true);
      expect(_line1(device.sent), isNot('EARLY'));

      x52.notice(['ACTIVITY', '> TRADING', '']);
      expect(_lines(device.sent), ['ACTIVITY', '> TRADING', '']);
      async.elapse(const Duration(seconds: 2));
      expect(_line1(device.sent), 'ACTIVITY');
      // Another one has its own 3 seconds.
      x52.notice(['ACTIVITY', '> MINING', '']);
      async.elapse(const Duration(milliseconds: 2900));
      expect(_lines(device.sent)[1], '> MINING');
      async.elapse(const Duration(milliseconds: 200));
      expect(_lines(device.sent)[1], startsWith('Pad #13'));
      x52.notice(['HUD OPACITY', '', ''], time: const Duration(seconds: 2));
      async.elapse(const Duration(milliseconds: 1900));
      expect(_line1(device.sent), 'HUD OPACITY');
      async.elapse(const Duration(milliseconds: 200));
      expect(_line1(device.sent), isNot('HUD OPACITY'));
      x52.configure(enabled: false);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
