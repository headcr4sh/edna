import 'package:edna/input/x52_display.dart' show x52DockingLines, x52JumpLines;
import 'package:edna/exploration/hyperspace_leg.dart' show HyperspaceLeg;
import 'package:edna/station/landing_pad.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _ev(
  final String event, [
  final Map<String, Object?> fields = const {},
]) => {'timestamp': '2026-12-18T12:00:00Z', 'event': event, ...fields};

void main() {
  group('landingPadPosition', () {
    test("is EDDI's table", () {
      expect(landingPadPosition('Coriolis', 1), (
        clock: 6,
        distance: PadDistance.near,
      ));
      expect(landingPadPosition('Orbis', 13), (
        clock: 9,
        distance: PadDistance.mid,
      ));
      expect(landingPadPosition('Ocellus', 25), (
        clock: 12,
        distance: PadDistance.far,
      ));
      expect(landingPadPosition('AsteroidBase', 45), (
        clock: 5,
        distance: PadDistance.far,
      ));
    });

    test('goes round the clock from 6, near before far', () {
      var previous = 6;
      for (var pad = 1; pad <= 45; pad++) {
        final position = landingPadPosition('Coriolis', pad)!;
        final step = (position.clock - previous) % 12;
        expect(step, anyOf(0, 1), reason: 'pad $pad');
        previous = position.clock;
      }
    });

    test('is not known elsewhere, nor for pads which are not there', () {
      for (final type in ['Outpost', 'CraterPort', 'FleetCarrier', null]) {
        expect(landingPadPosition(type, 1), isNull, reason: '$type');
      }
      expect(landingPadPosition('Coriolis', 0), isNull);
      expect(landingPadPosition('Coriolis', 46), isNull);
    });
  });

  group('DockingTracker', () {
    Map<String, dynamic> surfaceGrant() => _ev('DockingGranted', {
      'StationName': 'Aurelian Grand',
      'StationType': 'SurfaceStation',
      'MarketID': 4412014339,
      'LandingPad': 19,
    });

    test(
      'resolves a generic Dodec grant by market and keeps AutoDock',
      () async {
        final tracker = DockingTracker()..apply(surfaceGrant());
        expect(tracker.guide, isNull);
        final resolved = tracker.resolveStationType((market) async {
          expect(market, 4412014339);
          return 'Dodec';
        });
        tracker.apply(_ev('Music', {'MusicTrack': 'DockingComputer'}));
        expect(await resolved, isTrue);
        expect(tracker.autodocking, isTrue);
        expect(tracker.granted?.stationType, 'Dodec');
        expect(tracker.granted?.position, landingPadPosition('Dodec', 19));
        expect(tracker.guide, (
          layout: DockingGuideLayout.starport,
          pad: 19,
          deadline: DateTime.utc(2026, 12, 18, 12, 10),
        ));
      },
    );

    test('does not guess a layout for unknown or planetary stations', () async {
      final tracker = DockingTracker()..apply(surfaceGrant());
      for (final type in [null, 'SurfaceStation', 'CraterPort']) {
        expect(await tracker.resolveStationType((_) async => type), isFalse);
        expect(tracker.guide, isNull);
        expect(tracker.granted?.pad, 19);
      }
    });

    test('ignores a late result after docking or a new assignment', () async {
      for (final event in [
        _ev('Docked'),
        _ev('DockingCancelled'),
        {...surfaceGrant(), 'MarketID': 42},
      ]) {
        final tracker = DockingTracker()..apply(surfaceGrant());
        final resolved = tracker.resolveStationType((_) async => 'Dodec');
        tracker.apply(event);
        expect(await resolved, isFalse);
        expect(tracker.guide, isNull);
      }
    });

    test('holds the pad from DockingGranted until docked', () {
      final tracker = DockingTracker();
      expect(
        tracker.apply(
          _ev('DockingGranted', {
            'StationName': 'Jameson Memorial',
            'StationType': 'Orbis',
            'LandingPad': 35,
          }),
        ),
        isTrue,
      );
      expect(tracker.granted?.pad, 35);
      expect(tracker.granted?.station, 'Jameson Memorial');
      expect(tracker.granted?.position, (clock: 3, distance: PadDistance.near));
      expect(tracker.granted?.grantedAt, DateTime.utc(2026, 12, 18, 12));
      expect(tracker.guide?.layout, DockingGuideLayout.starport);
      expect(tracker.apply(_ev('Music')), isFalse);
      expect(tracker.apply(_ev('Docked')), isTrue);
      expect(tracker.granted, isNull);
      expect(tracker.guide, isNull);
      expect(tracker.apply(_ev('Docked')), isFalse);
    });

    test('selects the carrier guide for the matching 16-pad request', () {
      final tracker = DockingTracker()
        ..apply(
          _ev('DockingRequested', {
            'StationType': 'FleetCarrier',
            'MarketID': 42,
            'LandingPads': {'Small': 4, 'Medium': 4, 'Large': 8},
          }),
        );
      Map<String, dynamic> grant(final int market, final int pad) => _ev(
        'DockingGranted',
        {'StationType': 'FleetCarrier', 'MarketID': market, 'LandingPad': pad},
      );

      tracker.apply(grant(24, 15));
      expect(tracker.guide, isNull);
      tracker.apply(grant(42, 17));
      expect(tracker.guide, isNull);
      tracker.apply(grant(42, 15));
      expect(tracker.guide, (
        layout: DockingGuideLayout.fleetCarrier,
        pad: 15,
        deadline: DateTime.utc(2026, 12, 18, 12, 10),
      ));
      expect(tracker.granted?.position, isNull);

      tracker.apply(_ev('Docked'));
      expect(tracker.guide, isNull);
      tracker.apply(grant(42, 15));
      expect(tracker.guide, isNull);
    });

    test('does not use the fleet deck for a squadron carrier', () {
      final tracker = DockingTracker()
        ..apply(
          _ev('DockingRequested', {
            'StationType': 'FleetCarrier',
            'MarketID': 42,
            'LandingPads': {'Small': 8, 'Medium': 8, 'Large': 16},
          }),
        )
        ..apply(
          _ev('DockingGranted', {
            'StationType': 'FleetCarrier',
            'MarketID': 42,
            'LandingPad': 15,
          }),
        );
      expect(tracker.guide, isNull);
      expect(tracker.granted?.pad, 15);
    });

    test('tracks the docking computer only while a pad is assigned', () {
      final tracker = DockingTracker();
      final computer = _ev('Music', {'MusicTrack': 'DockingComputer'});
      expect(tracker.apply(computer), isFalse);

      tracker.apply(_ev('DockingGranted', {'LandingPad': 2}));
      expect(tracker.autodocking, isFalse);
      expect(tracker.apply(computer), isTrue);
      expect(tracker.autodocking, isTrue);
      expect(tracker.apply(computer), isFalse);
      expect(tracker.apply(_ev('Music', {'MusicTrack': 'GalaxyMap'})), isFalse);
      expect(tracker.autodocking, isTrue);
      expect(tracker.apply(_ev('Music', {'MusicTrack': 'NoTrack'})), isTrue);
      expect(tracker.autodocking, isFalse);

      tracker.apply(computer);
      expect(tracker.apply(_ev('DockingCancelled')), isTrue);
      expect(tracker.autodocking, isFalse);
    });

    test('forgets the pad when the docking ends otherwise', () {
      for (final end in [
        'DockingCancelled',
        'DockingTimeout',
        'DockingDenied',
        'SupercruiseEntry',
        'StartJump',
        'Died',
        'Shutdown',
      ]) {
        final tracker = DockingTracker()
          ..apply(
            _ev('DockingGranted', {'StationType': 'Outpost', 'LandingPad': 2}),
          );
        expect(tracker.granted?.position, isNull, reason: 'an outpost');
        expect(tracker.apply(_ev(end)), isTrue, reason: end);
        expect(tracker.granted, isNull, reason: end);
      }
    });
  });

  test('dockingTimeLeft counts the ten minutes down', () {
    final granted = DateTime.utc(2026, 12, 18, 12);
    final docking = (
      station: null,
      stationType: 'Orbis',
      pad: 1,
      position: null,
      grantedAt: granted,
    );
    expect(dockingTimeLeft(docking, granted), dockingWindow);
    expect(
      dockingTimeLeft(docking, granted.add(const Duration(minutes: 4))),
      const Duration(minutes: 6),
    );
    expect(
      dockingTimeLeft(docking, granted.add(const Duration(hours: 1))),
      Duration.zero,
    );
    expect(
      dockingTimeLeft((
        station: null,
        stationType: null,
        pad: 1,
        position: null,
        grantedAt: null,
      ), granted),
      isNull,
    );
  });

  group('x52DockingLines', () {
    final granted = DateTime.utc(2026, 12, 18, 12);
    final docking = (
      station: 'Jameson Memorial',
      stationType: 'Orbis',
      pad: 28,
      position: (clock: 1, distance: PadDistance.mid),
      grantedAt: granted,
    );
    List<String> at(final Duration after, {required final bool gear}) =>
        x52DockingLines(
          docking,
          landingGearDown: gear,
          now: granted.add(after),
        );

    test('counts the ten minutes down, right aligned', () {
      expect(at(Duration.zero, gear: true), [
        '> DOCKING  10:00',
        'Pad #28   [R←→G]',
        "1 o'clock mid",
      ]);
      expect(
        at(const Duration(seconds: 591), gear: true)[0],
        '> DOCKING  00:09',
      );
      expect(
        at(const Duration(minutes: 12), gear: true)[0],
        '> DOCKING  00:00',
      );
    });

    test('warns every other second while the landing gear is up', () {
      expect(at(Duration.zero, gear: false)[0], '!LANDING GEAR!');
      expect(
        at(const Duration(seconds: 1), gear: false)[0],
        '> DOCKING  09:59',
      );
      expect(at(const Duration(seconds: 2), gear: false)[0], '!LANDING GEAR!');
    });

    test('shows the pad alone where its place is not known', () {
      expect(
        x52DockingLines(
          (
            station: null,
            stationType: 'Outpost',
            pad: 3,
            position: null,
            grantedAt: null,
          ),
          landingGearDown: true,
          now: granted,
        ),
        ['> DOCKING', 'Pad #3', ''],
      );
    });

    test('every line fits the display', () {
      for (var pad = 1; pad <= 45; pad++) {
        final lines = x52DockingLines(
          (
            station: null,
            stationType: 'Coriolis',
            pad: pad,
            position: landingPadPosition('Coriolis', pad),
            grantedAt: granted,
          ),
          landingGearDown: true,
          now: granted,
        );
        for (final line in lines) {
          expect(line.length, lessThanOrEqualTo(16), reason: line);
        }
      }
    });
  });

  test('x52JumpLines shows countdown, flight ETA and destination', () {
    final start = DateTime.utc(2026, 12, 18, 12);
    final jump = HyperspaceLeg(
      destination: 'Lyncis Sector KM-W c1-10',
      startedAt: start,
    );
    expect(x52JumpLines(jump, now: start), [
      'Jump in 5s',
      'Lyncis Sector',
      'KM-W c1-10',
    ]);
    expect(
      x52JumpLines(jump, now: start.add(const Duration(seconds: 5)))[0],
      'Jumping: ETA 13s',
    );
    expect(
      x52JumpLines(jump, now: start.add(const Duration(seconds: 30)))[0],
      'Jumping',
    );
  });
}
