import 'package:flutter/material.dart' show ChangeNotifier;

/// Docked, (on a landing pad)
final _flagDocked = 0x00000001;

/// Landed, (on planet surface)
final _flagLanded = 0x00000002;

/// Landing Gear Down
final _flagLandingGearDown = 0x00000004;

/// Shields Up
final _flagShieldsUp = 0x00000008;

/// Supercruise
final _flagSupercruise = 0x00000010;

/// Flight Assist Off
final _flagFlightAssistOff = 0x00000020;

/// Hardpoints Deployed
final _flagHardpointsDeployed = 0x00000040;

/// In Wing
final _flagInWing = 0x00000080;

/// Lights On
final _flagLightsOn = 0x00000100;

/// Cargo Scoop Deployed
final _flagCargoScoopDeployed = 0x00000200;

/// Silent Running
final _flagSilentRunning = 0x00000400;

/// Scooping Fuel
final _flagScoopingFuel = 0x00000800;

/// Srv Handbrake
final _flagSrvHandbrake = 0x00001000;

/// Fsd Mass Locked
final _flagFsdMassLocked = 0x00010000;

/// Fsd Charging
final _flagFsdCharging = 0x00020000;

/// Fsd Cooldown
final _flagFsdCooldown = 0x00040000;

/// Night Vision
final _flagNightVision = 0x10000000;

/// Srv Turret deployed (Flags)
final _flagSrvTurret = 0x00002000;

/// Srv under ship (Flags)
final _flagSrvUnderShip = 0x00004000;

/// Srv drive assist (Flags)
final _flagSrvDriveAssist = 0x00008000;

/// In the ship - as opposed to a fighter or an SRV (Flags)
final _flagInMainShip = 0x01000000;

/// In a fighter (Flags)
final _flagInFighter = 0x02000000;

/// In an SRV (Flags)
final _flagInSrv = 0x04000000;

/// Fuel below 25% (Flags)
final _flagLowFuel = 0x00080000;

/// Overheating, above 100% (Flags)
final _flagOverHeating = 0x00100000;

/// Latitude and longitude are known (Flags)
final _flagHasLatLong = 0x00200000;

/// In danger (Flags)
final _flagIsInDanger = 0x00400000;

/// Being interdicted (Flags)
final _flagBeingInterdicted = 0x00800000;

/// The altitude is relative to the average radius of the planet, not to the
/// surface below (Flags)
final _flagAltitudeFromAverageRadius = 0x20000000;

/// In a hyperspace jump (Flags)
final _flagFsdJump = 0x40000000;

/// Srv high beams (Flags)
final _flagSrvHighBeam = 0x80000000;

/// On foot, in the suit of the commander (Flags2)
final _flag2OnFoot = 0x00000001;

/// In a taxi (Flags2)
final _flag2InTaxi = 0x00000002;

/// In a multicrew session (Flags2)
final _flag2InMulticrew = 0x00000004;

/// On foot inside a station (Flags2)
final _flag2OnFootInStation = 0x00000008;

/// On foot on a planet's surface (Flags2)
final _flag2OnFootOnPlanet = 0x00000010;

/// Aiming down the sight of a weapon (Flags2)
final _flag2AimDownSight = 0x00000020;

/// Low oxygen (Flags2)
final _flag2LowOxygen = 0x00000040;

/// Low health (Flags2)
final _flag2LowHealth = 0x00000080;

/// Cold (Flags2)
final _flag2Cold = 0x00000100;

/// Hot (Flags2)
final _flag2Hot = 0x00000200;

/// Gliding (Flags2)
final _flag2GlideMode = 0x00001000;

/// Very cold (Flags2)
final _flag2VeryCold = 0x00000400;

/// Very hot (Flags2)
final _flag2VeryHot = 0x00000800;

/// On foot inside a hangar (Flags2)
final _flag2OnFootInHangar = 0x00002000;

/// On foot in a social space (Flags2)
final _flag2OnFootSocialSpace = 0x00004000;

/// On foot outside, e.g. on a planet or in a settlement exterior (Flags2)
final _flag2OnFootExterior = 0x00008000;

/// The atmosphere around the commander is breathable (Flags2)
final _flag2BreathableAtmosphere = 0x00010000;

/// In someone else's ship, telepresent (Flags2)
final _flag2TelepresenceMulticrew = 0x00020000;

/// In someone else's ship, physically (Flags2)
final _flag2PhysicalMulticrew = 0x00040000;

/// The hyperdrive charges for a hyperspace jump (Flags2); `fsdCharging`
/// (Flags) also covers supercruise
final _flag2FsdHyperdriveCharging = 0x00080000;

/// Where the player is: the ship, an SRV, on foot - which are mutually
/// exclusive - or not known because no game session tells.
enum PlayerLocation { ship, srv, onFoot, unknown }

/// Hud in Analysis mode
final _flagHudInAnalysisMode = 0x08000000;

enum GuiFocus {
  noFocus,
  internalPanel,
  externalPanel,
  commsPanel,
  rolePanel,
  stationServices,
  galaxyMap,
  systemMap,
  orrery,
  fssMode,
  ssaMode,
  codex,
}

enum HudMode { combat, analysis }

/// See: https://elite-journal.readthedocs.io/en/latest/Status%20File/
class Status with ChangeNotifier {
  final DateTime _timestamp;
  // final String _event;
  final int _flags;
  final int _flags2;
  final int _guiFocus;

  /// Set for statuses a server told us about: the server decides whether its
  /// status file is current, see [Status.fromServer].
  final bool? _online;

  /// How long the status file may go unwritten before the game counts as
  /// offline. Long: the game writes it only when something changes, and a
  /// game which freezes for a while - or idles - is still running.
  static const Duration staleAfter = Duration(minutes: 5);

  /// How long ago the game wrote this status.
  Duration get age => DateTime.now().difference(_timestamp);

  bool get online => _online ?? age < staleAfter;
  bool get offline => !online;

  /// The raw flags, see [Status.fromServer].
  int get flags => _flags;

  /// The raw second set of flags, see [Status.fromServer].
  int get flags2 => _flags2;

  /// The raw GUI focus value, see [Status.fromServer].
  int get guiFocusValue => _guiFocus;

  bool _isFlagSet(final int flag) => _flags & flag == flag;

  bool get docked => _isFlagSet(_flagDocked);
  bool get landed => _isFlagSet(_flagLanded);
  bool get landingGearDown => _isFlagSet(_flagLandingGearDown);
  bool get shieldsUp => _isFlagSet(_flagShieldsUp);
  bool get supercruise => _isFlagSet(_flagSupercruise);
  bool get flightAssistOff => _isFlagSet(_flagFlightAssistOff);
  bool get hardpointsDeployed => _isFlagSet(_flagHardpointsDeployed);
  bool get lightsOn => _isFlagSet(_flagLightsOn);
  bool get cargoScoopDeployed => _isFlagSet(_flagCargoScoopDeployed);
  bool get silentRunning => _isFlagSet(_flagSilentRunning);
  bool get scoopingFuel => _isFlagSet(_flagScoopingFuel);
  bool get fsdMassLocked => _isFlagSet(_flagFsdMassLocked);
  bool get fsdCharging => _isFlagSet(_flagFsdCharging);
  bool get fsdCooldown => _isFlagSet(_flagFsdCooldown);
  bool get inWing => _isFlagSet(_flagInWing);
  bool get lowFuel => _isFlagSet(_flagLowFuel);
  bool get overHeating => _isFlagSet(_flagOverHeating);
  bool get hasLatLong => _isFlagSet(_flagHasLatLong);
  bool get inDanger => _isFlagSet(_flagIsInDanger);
  bool get beingInterdicted => _isFlagSet(_flagBeingInterdicted);
  bool get altitudeFromAverageRadius =>
      _isFlagSet(_flagAltitudeFromAverageRadius);
  bool get inHyperspace => _isFlagSet(_flagFsdJump);
  bool get nightVision => _isFlagSet(_flagNightVision);

  bool _isFlag2Set(final int flag) => _flags2 & flag == flag;

  /// Where the player is, see [PlayerLocation]. Only a game session in which
  /// the player is known to be somewhere tells this.
  PlayerLocation get location {
    if (_isFlag2Set(_flag2OnFoot)) return PlayerLocation.onFoot;
    if (_isFlagSet(_flagInSrv)) return PlayerLocation.srv;
    if (_isFlagSet(_flagInMainShip) || _isFlagSet(_flagInFighter)) {
      return PlayerLocation.ship;
    }
    return PlayerLocation.unknown;
  }

  bool get srvTurretDeployed => _isFlagSet(_flagSrvTurret);
  bool get srvUnderShip => _isFlagSet(_flagSrvUnderShip);
  bool get srvDriveAssist => _isFlagSet(_flagSrvDriveAssist);
  bool get srvHighBeam => _isFlagSet(_flagSrvHighBeam);
  bool get srvHandbrake => _isFlagSet(_flagSrvHandbrake);

  bool get inTaxi => _isFlag2Set(_flag2InTaxi);
  bool get inMulticrew => _isFlag2Set(_flag2InMulticrew);
  bool get onFootInStation => _isFlag2Set(_flag2OnFootInStation);
  bool get onFootOnPlanet => _isFlag2Set(_flag2OnFootOnPlanet);
  bool get onFootInHangar => _isFlag2Set(_flag2OnFootInHangar);
  bool get onFootSocialSpace => _isFlag2Set(_flag2OnFootSocialSpace);
  bool get onFootExterior => _isFlag2Set(_flag2OnFootExterior);
  bool get aimDownSight => _isFlag2Set(_flag2AimDownSight);
  bool get lowOxygen => _isFlag2Set(_flag2LowOxygen);
  bool get lowHealth => _isFlag2Set(_flag2LowHealth);
  bool get veryCold => _isFlag2Set(_flag2VeryCold);
  bool get veryHot => _isFlag2Set(_flag2VeryHot);
  bool get telepresenceMulticrew => _isFlag2Set(_flag2TelepresenceMulticrew);
  bool get physicalMulticrew => _isFlag2Set(_flag2PhysicalMulticrew);

  /// The hyperdrive is charging for a hyperspace jump, not for supercruise.
  bool get fsdHyperdriveCharging => _isFlag2Set(_flag2FsdHyperdriveCharging);
  bool get cold => _isFlag2Set(_flag2Cold);
  bool get hot => _isFlag2Set(_flag2Hot);
  bool get glideMode => _isFlag2Set(_flag2GlideMode);
  bool get breathableAtmosphere => _isFlag2Set(_flag2BreathableAtmosphere);
  bool get hudInAnalysisMode => _isFlagSet(_flagHudInAnalysisMode);
  bool get hudInCombatMode => !_isFlagSet(_flagHudInAnalysisMode);
  HudMode get hudMode => hudInAnalysisMode ? HudMode.analysis : HudMode.combat;

  GuiFocus get guiFocus =>
      (_guiFocus >= 0 && _guiFocus < GuiFocus.values.length)
      ? GuiFocus.values[_guiFocus]
      : GuiFocus.noFocus;

  Status({
    required this._timestamp,
    required String event,
    required this._flags,
    this._guiFocus = 0,
    this._flags2 = 0,
    this._online,
  });

  /// The status as a server instance reported it, see `GameStateMessage`. The
  /// client cannot judge [online] itself: it has no status file and its clock
  /// may differ from the one of the ship.
  factory Status.fromServer({
    required bool online,
    required int flags,
    required int flags2,
    required int guiFocus,
  }) => Status(
    timestamp: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    event: 'Status',
    flags: flags,
    flags2: flags2,
    guiFocus: guiFocus,
    online: online,
  );

  factory Status.fromJson(Map<String, dynamic> json) {
    final timestampStr =
        json['timestamp'] as String? ??
        DateTime.now().toUtc().toIso8601String();
    final eventStr = json['event'] as String? ?? 'Status';
    final flagsVal = json['Flags'] as int? ?? 0;
    final flags2Val = json['Flags2'] as int? ?? 0;
    final guiFocusVal = json['GuiFocus'] as int? ?? 0;
    return Status(
      timestamp: DateTime.tryParse(timestampStr) ?? DateTime.now().toUtc(),
      event: eventStr,
      flags: flagsVal,
      flags2: flags2Val,
      guiFocus: guiFocusVal,
    );
  }
}
