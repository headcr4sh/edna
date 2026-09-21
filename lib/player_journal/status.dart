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

enum HudMode {
  combat,
  analysis,
}

/// See: https://elite-journal.readthedocs.io/en/latest/Status%20File/
class Status with ChangeNotifier {
  final DateTime _timestamp;
  // final String _event;
  final int _flags;
  final int _guiFocus;

  bool get online => DateTime.now().difference(_timestamp).inSeconds < 60;
  bool get offline => !online;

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
  bool get nightVision => _isFlagSet(_flagNightVision);
  bool get hudInAnalysisMode => _isFlagSet(_flagHudInAnalysisMode);
  bool get hudInCombatMode => !_isFlagSet(_flagHudInAnalysisMode);
  HudMode get hudMode => hudInAnalysisMode ? HudMode.analysis : HudMode.combat;

  GuiFocus get guiFocus => (_guiFocus >= 0 && _guiFocus < GuiFocus.values.length)
      ? GuiFocus.values[_guiFocus]
      : GuiFocus.noFocus;

  Status({
    required DateTime timestamp,
    required String event,
    required int flags,
    int guiFocus = 0,
  })  : _timestamp = timestamp,
        _flags = flags,
        _guiFocus = guiFocus;


  factory Status.fromJson(Map<String, dynamic> json) {
    final timestampStr = json['timestamp'] as String? ?? DateTime.now().toUtc().toIso8601String();
    final eventStr = json['event'] as String? ?? 'Status';
    final flagsVal = json['Flags'] as int? ?? 0;
    final guiFocusVal = json['GuiFocus'] as int? ?? 0;
    return Status(
      timestamp: DateTime.tryParse(timestampStr) ?? DateTime.now().toUtc(),
      event: eventStr,
      flags: flagsVal,
      guiFocus: guiFocusVal,
    );
  }

}
