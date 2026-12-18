import 'package:edna/l10n/tr.dart';

/// An action in Elite Dangerous which E.D.N.A. can trigger for the player.
///
/// Actions are identified by the name Elite Dangerous gives them in its key
/// bindings files (see `InputPreset.parse`), because that is the only name
/// both the key bindings on the machine running the game and E.D.N.A. instances
/// which only want an action to be triggered have in common.
///
/// Add new actions here - using the element names of the bindings file - and
/// trigger them with `EdnaActions.trigger`.
enum GameAction {
  /// Lowers or raises the landing gear.
  landingGear('LandingGearToggle', 'Landing gear'),

  /// Turns flight assist on or off.
  flightAssist('ToggleFlightAssist', 'Flight assist'),

  /// Deploys or retracts the cargo scoop.
  cargoScoop('ToggleCargoScoop', 'Cargo scoop'),

  /// Deploys or retracts the hardpoints (wings).
  hardpoints('DeployHardpointToggle', 'Hardpoints'),

  /// Switches night vision on or off.
  nightVision('NightVisionToggle', 'Night vision'),

  /// Switches the ship spotlight on or off.
  shipLights('ShipSpotLightToggle', 'Ship lights'),

  /// Enters or leaves supercruise.
  supercruise('Supercruise', 'Supercruise'),

  /// Switches the cockpit between combat and analysis mode; in the SRV.
  cockpitMode('PlayerHUDModeToggle', 'Switch cockpit mode'),
  srvCockpitMode('PlayerHUDModeToggle_Buggy', 'Switch cockpit mode'),

  /// Opens and closes the Full Spectrum System Scanner.
  fssEnter('ExplorationFSSEnter', 'Full Spectrum System Scanner'),
  fssQuit('ExplorationFSSQuit', 'Leave the FSS'),

  // The camera suite. Movement and rotation are single key presses here: a
  // short nudge of the camera each.

  /// Opens or closes the camera suite.
  cameraSuite('PhotoCameraToggle', 'Camera suite'),

  /// Switches the free camera on or off.
  freeCamera('ToggleFreeCam', 'Free camera'),

  /// Shows or hides the HUD while the free camera is on.
  freeCameraHud('FreeCamToggleHUD', 'Camera HUD'),

  /// Leaves the camera.
  quitCamera('QuitCamera', 'Quit camera'),

  /// Selects the previous / next vanity camera.
  vanityPrevious('VanityCameraScrollLeft', 'Previous vanity camera'),
  vanityNext('VanityCameraScrollRight', 'Next vanity camera'),

  cameraZoomIn('FreeCamZoomIn', 'Camera zoom in'),
  cameraZoomOut('FreeCamZoomOut', 'Camera zoom out'),
  cameraFStopUp('FStopInc', 'Camera f-stop up'),
  cameraFStopDown('FStopDec', 'Camera f-stop down'),
  cameraFaster('FreeCamSpeedInc', 'Camera faster'),
  cameraSlower('FreeCamSpeedDec', 'Camera slower'),

  cameraForward('MoveFreeCamForward', 'Camera forward'),
  cameraBackward('MoveFreeCamBackwards', 'Camera backward'),
  cameraLeft('MoveFreeCamLeft', 'Camera left'),
  cameraRight('MoveFreeCamRight', 'Camera right'),
  cameraUp('MoveFreeCamUp', 'Camera up'),
  cameraDown('MoveFreeCamDown', 'Camera down'),

  cameraPitchUp('PitchCameraUp', 'Camera pitch up'),
  cameraPitchDown('PitchCameraDown', 'Camera pitch down'),
  cameraYawLeft('YawCameraLeft', 'Camera yaw left'),
  cameraYawRight('YawCameraRight', 'Camera yaw right'),
  cameraRollLeft('RollCameraLeft', 'Camera roll left'),
  cameraRollRight('RollCameraRight', 'Camera roll right');

  const GameAction(this.bindingName, this._label);

  /// The name of this action in Elite Dangerous' key bindings file.
  final String bindingName;

  /// A short human readable name, for use in messages.
  final String _label;

  /// [_label] in the language of the user.
  String get label => tr(_label);

  /// The action whose [bindingName] is [name], `null` if E.D.N.A. does not
  /// know an action of that name.
  static GameAction? byBindingName(final String? name) =>
      name == null ? null : _byBindingName[name];

  static final Map<String, GameAction> _byBindingName = {
    for (final action in GameAction.values) action.bindingName: action,
  };
}
