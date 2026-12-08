import 'package:edna/input/action_emitter.dart' show ActionException;
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/material.dart';

/// The controls of the camera suite of Elite Dangerous: opening it, switching
/// to the free camera, lens, and moving and turning the camera.
///
/// Like the ship controls this only works on clients, which send the key
/// presses to their server; the app only offers the page there.
class CameraSuitePage extends StatefulWidget {
  const CameraSuitePage({super.key});

  @override
  State<CameraSuitePage> createState() => _CameraSuitePageState();
}

class _CameraSuitePageState extends State<CameraSuitePage> {
  final _session = SessionStorage();
  final _actions = EdnaActions();

  @override
  void initState() {
    super.initState();
    _session.addListener(_changed);
    _actions.addListener(_changed);
  }

  @override
  void dispose() {
    _session.removeListener(_changed);
    _actions.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _trigger(final GameAction action) async {
    try {
      await _actions.trigger(action);
    } on ActionException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(final BuildContext context) {
    final running = _session.isGameRunning;
    final reason = !running
        ? 'No active game session. Controls disabled.'
        : _actions.unavailableReason;
    return Scaffold(
      backgroundColor: EdnaTheme.bgBlack,
      body: ListView(
        key: const PageStorageKey('camera-suite'),
        padding: const EdgeInsets.all(12),
        children: [
          if (reason != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                reason,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          _panel('Camera', Icons.photo_camera, [
            _button('Camera suite', Icons.photo_camera, GameAction.cameraSuite),
            _button('Free camera', Icons.videocam, GameAction.freeCamera),
            _button(
              'Hide / show HUD',
              Icons.hide_image,
              GameAction.freeCameraHud,
            ),
            _button('Quit camera', Icons.close, GameAction.quitCamera),
            _button(
              'Previous vanity',
              Icons.chevron_left,
              GameAction.vanityPrevious,
            ),
            _button('Next vanity', Icons.chevron_right, GameAction.vanityNext),
          ]),
          _panel('Lens & speed', Icons.camera, [
            _button('Zoom in', Icons.zoom_in, GameAction.cameraZoomIn),
            _button('Zoom out', Icons.zoom_out, GameAction.cameraZoomOut),
            _button(
              'F-stop +',
              Icons.add_circle_outline,
              GameAction.cameraFStopUp,
            ),
            _button(
              'F-stop −',
              Icons.remove_circle_outline,
              GameAction.cameraFStopDown,
            ),
            _button('Faster', Icons.fast_forward, GameAction.cameraFaster),
            _button('Slower', Icons.fast_rewind, GameAction.cameraSlower),
          ]),
          _panel('Move (one nudge per tap)', Icons.open_with, [
            _button('Forward', Icons.arrow_upward, GameAction.cameraForward),
            _button(
              'Backward',
              Icons.arrow_downward,
              GameAction.cameraBackward,
            ),
            _button('Left', Icons.arrow_back, GameAction.cameraLeft),
            _button('Right', Icons.arrow_forward, GameAction.cameraRight),
            _button('Up', Icons.keyboard_double_arrow_up, GameAction.cameraUp),
            _button(
              'Down',
              Icons.keyboard_double_arrow_down,
              GameAction.cameraDown,
            ),
          ]),
          _panel('Turn (one nudge per tap)', Icons.threesixty, [
            _button('Pitch up', Icons.north, GameAction.cameraPitchUp),
            _button('Pitch down', Icons.south, GameAction.cameraPitchDown),
            _button('Yaw left', Icons.west, GameAction.cameraYawLeft),
            _button('Yaw right', Icons.east, GameAction.cameraYawRight),
            _button('Roll left', Icons.rotate_left, GameAction.cameraRollLeft),
            _button(
              'Roll right',
              Icons.rotate_right,
              GameAction.cameraRollRight,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _panel(
    final String title,
    final IconData icon,
    final List<Widget> buttons,
  ) => EdnaTheme.buildPanel(
    children: [
      EdnaTheme.buildHeader(title, icon),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
      ),
    ],
  );

  Widget _button(
    final String label,
    final IconData icon,
    final GameAction action,
  ) {
    final enabled =
        _session.isGameRunning &&
        _actions.canTriggerFromUserInterface &&
        _actions.isActionAvailable(action);
    return FilledButton.tonalIcon(
      key: ValueKey('camera-${action.bindingName}'),
      icon: Icon(icon),
      label: Text(label),
      onPressed: enabled ? () => _trigger(action) : null,
    );
  }
}
