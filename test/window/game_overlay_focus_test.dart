import 'package:edna/carrier/carrier_transit.dart';
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/player_journal/status.dart' show GuiFocus, Status;
import 'package:edna/window/game_overlay.dart' show GameOverlay;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Main Menu overrides stale cockpit and panel state until play resumes',
    () {
      final ship = Status.fromJson({'Flags': 1 << 24, 'GuiFocus': 5});
      final empty = Status.fromJson({'Flags': 0});
      GuiFocus focus(Status status, String? track, {bool active = true}) =>
          GameOverlay.resolveFocus(
            status.guiFocus,
            status.location,
            musicTrack: track,
            commanderActive: active,
          );

      expect(
        focus(ship, 'FleetCarrier_Managment', active: false),
        GuiFocus.mainMenu,
      );
      expect(focus(empty, null, active: false), GuiFocus.mainMenu);
      expect(focus(empty, 'MainMenu'), GuiFocus.mainMenu);
      expect(focus(ship, 'MainMenu'), GuiFocus.mainMenu);
      expect(focus(ship, 'Starport'), GuiFocus.stationServices);
    },
  );

  test('only a ride aboard a carrier overrides the current game focus', () {
    final status = Status.fromJson({'GuiFocus': 5});
    GuiFocus focus([HyperspaceLeg? jump]) =>
        GameOverlay.resolveFocus(status.guiFocus, status.location, jump: jump);
    expect(
      focus(
        HyperspaceLeg(
          startedAt: DateTime.utc(2026),
          destination: 'Sol',
          carrier: const CarrierTransit(label: 'Carrier'),
        ),
      ),
      GuiFocus.carrierJump,
    );
    expect(focus(), GuiFocus.stationServices);
    expect(
      focus(HyperspaceLeg(startedAt: DateTime.utc(2026), destination: 'Sol')),
      GuiFocus.stationServices,
    );
  });

  test('the on-foot flag changes the base overlay when disembarking', () {
    final onFoot = Status.fromJson({'Flags2': 1, 'GuiFocus': 0});
    final boarded = Status.fromJson({'Flags': 1 << 24, 'GuiFocus': 0});

    expect(onFoot.guiFocus, GuiFocus.noFocus);
    expect(
      GameOverlay.resolveFocus(onFoot.guiFocus, onFoot.location),
      GuiFocus.onFoot,
    );
    expect(
      GameOverlay.resolveFocus(boarded.guiFocus, boarded.location),
      GuiFocus.noFocus,
    );
  });

  test('on-foot overlays yield to game panels and carrier management', () {
    final map = Status.fromJson({'Flags2': 1, 'GuiFocus': 6});
    final onFoot = Status.fromJson({'Flags2': 1, 'GuiFocus': 0});

    expect(
      GameOverlay.resolveFocus(map.guiFocus, map.location),
      GuiFocus.galaxyMap,
    );
    expect(
      GameOverlay.resolveFocus(
        onFoot.guiFocus,
        onFoot.location,
        musicTrack: 'FleetCarrier_Managment',
      ),
      GuiFocus.carrierManagement,
    );
    expect(
      GameOverlay.resolveFocus(onFoot.guiFocus, onFoot.location),
      GuiFocus.onFoot,
    );
  });
}
