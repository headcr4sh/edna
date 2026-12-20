/// How far from the entrance of a station a landing pad is, on its ring.
enum PadDistance { near, mid, far }

/// Where a landing pad is in a station, as seen flying in through the
/// entrance with the green lights on the right: the hour of a clock face
/// (1 to 12), and how far in.
typedef LandingPadPosition = ({int clock, PadDistance distance});

/// The stations whose 45 pads lie as [landingPadPosition] says, by their
/// `StationType` in the journal: the ones EDDI's "Docking granted" script
/// reports them for.
const Set<String> landingPadStationTypes = {
  'Coriolis',
  'Orbis',
  'Bernal',
  'Ocellus',
  'Dodec',
  'AsteroidBase',
};

/// Pads 1 to 45, from the "Landing pad report" script of EDDI
/// (https://github.com/EDCD/EDDI, `SpeechResponder/eddi.json`, Apache
/// License 2.0, see `assets/licenses/EDDI-Apache-2.0.txt`).
const List<LandingPadPosition> starportLandingPadPositions = [
  (clock: 6, distance: PadDistance.near),
  (clock: 6, distance: PadDistance.near),
  (clock: 6, distance: PadDistance.far),
  (clock: 6, distance: PadDistance.far),
  (clock: 7, distance: PadDistance.near),
  (clock: 7, distance: PadDistance.near),
  (clock: 7, distance: PadDistance.far),
  (clock: 7, distance: PadDistance.far),
  (clock: 8, distance: PadDistance.near),
  (clock: 8, distance: PadDistance.far),
  (clock: 9, distance: PadDistance.near),
  (clock: 9, distance: PadDistance.near),
  (clock: 9, distance: PadDistance.mid),
  (clock: 9, distance: PadDistance.far),
  (clock: 9, distance: PadDistance.far),
  (clock: 10, distance: PadDistance.near),
  (clock: 10, distance: PadDistance.near),
  (clock: 10, distance: PadDistance.far),
  (clock: 10, distance: PadDistance.far),
  (clock: 11, distance: PadDistance.near),
  (clock: 11, distance: PadDistance.near),
  (clock: 11, distance: PadDistance.far),
  (clock: 11, distance: PadDistance.far),
  (clock: 12, distance: PadDistance.near),
  (clock: 12, distance: PadDistance.far),
  (clock: 1, distance: PadDistance.near),
  (clock: 1, distance: PadDistance.near),
  (clock: 1, distance: PadDistance.mid),
  (clock: 1, distance: PadDistance.far),
  (clock: 1, distance: PadDistance.far),
  (clock: 2, distance: PadDistance.near),
  (clock: 2, distance: PadDistance.near),
  (clock: 2, distance: PadDistance.far),
  (clock: 2, distance: PadDistance.far),
  (clock: 3, distance: PadDistance.near),
  (clock: 3, distance: PadDistance.near),
  (clock: 3, distance: PadDistance.mid),
  (clock: 3, distance: PadDistance.far),
  (clock: 4, distance: PadDistance.near),
  (clock: 4, distance: PadDistance.far),
  (clock: 5, distance: PadDistance.near),
  (clock: 5, distance: PadDistance.near),
  (clock: 5, distance: PadDistance.mid),
  (clock: 5, distance: PadDistance.far),
  (clock: 5, distance: PadDistance.far),
];

/// Where [pad] is in a station of [stationType]; `null` where its layout is
/// not known: outposts, surface ports, settlements, carriers, megaships.
LandingPadPosition? landingPadPosition(
  final String? stationType,
  final int pad,
) =>
    landingPadStationTypes.contains(stationType) &&
        pad >= 1 &&
        pad <= starportLandingPadPositions.length
    ? starportLandingPadPositions[pad - 1]
    : null;

/// How long the player has to land once docking is granted: ten minutes,
/// as the Elite Dangerous Wiki says (https://elite-dangerous.fandom.com/wiki/Docking).
/// The journal does not tell; an estimate.
const Duration dockingWindow = Duration(minutes: 10);

/// A pad the station gave the player, from `DockingGranted`, at
/// [grantedAt] (`null` if the event has no time).
typedef LandingPadAssignment = ({
  String? station,
  String? stationType,
  int pad,
  LandingPadPosition? position,
  DateTime? grantedAt,
});

/// The time left to land at the pad of [docking] by [now], estimated with
/// [dockingWindow]; zero once over, `null` if the time of the grant is not
/// known.
Duration? dockingTimeLeft(
  final LandingPadAssignment docking,
  final DateTime now,
) {
  final grantedAt = docking.grantedAt;
  if (grantedAt == null) return null;
  final left = dockingWindow - now.difference(grantedAt);
  return left.isNegative ? Duration.zero : left;
}

/// The pad assigned to the player, from the journal: from `DockingGranted`
/// until the player docks or the docking is over otherwise.
class DockingTracker {
  /// The pad, `null` while none is assigned.
  LandingPadAssignment? get granted => _granted;
  LandingPadAssignment? _granted;

  /// Whether the journal reports the docking computer during this approach.
  bool get autodocking => _autodocking;
  bool _autodocking = false;

  /// The events after which no pad is assigned any more.
  static const _ends = {
    'Docked',
    'DockingCancelled',
    'DockingDenied',
    'DockingTimeout',
    'Undocked',
    'SupercruiseEntry',
    'StartJump',
    'FSDJump',
    'Died',
    'LoadGame',
    'Shutdown',
  };

  /// Applies a journal event and reports a change to the pad or autopilot.
  bool apply(final Map<String, dynamic> json) {
    final event = json['event'];
    if (event == 'DockingGranted') {
      final pad = json['LandingPad'];
      if (pad is! int) return false;
      final type = json['StationType'] is String
          ? json['StationType'] as String
          : null;
      _autodocking = false;
      _granted = (
        station: json['StationName'] is String
            ? json['StationName'] as String
            : null,
        stationType: type,
        pad: pad,
        position: landingPadPosition(type, pad),
        grantedAt: DateTime.tryParse('${json['timestamp']}')?.toUtc(),
      );
      return true;
    }
    if (_granted == null) return false;
    if (_ends.contains(event)) {
      clear();
      return true;
    }
    if (event == 'Music' && json['MusicTrack'] is String) {
      final autodocking = switch (json['MusicTrack']) {
        'DockingComputer' => true,
        // These menus can change the music while the computer is still flying.
        'GalaxyMap' || 'SystemMap' || 'FleetCarrier_Managment' => _autodocking,
        _ => false,
      };
      if (autodocking == _autodocking) return false;
      _autodocking = autodocking;
      return true;
    }
    return false;
  }

  void clear() {
    _granted = null;
    _autodocking = false;
  }
}
