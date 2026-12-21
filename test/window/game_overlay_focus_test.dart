import 'package:edna/player_journal/status.dart' show GuiFocus, Status;
import 'package:edna/window/game_overlay.dart' show GameOverlay;
import 'package:flutter_test/flutter_test.dart';

void main() {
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
