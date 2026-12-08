import 'package:edna/input/action_emitter.dart' show ActionException;
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:edna/l10n/tr.dart';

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
        ? tr('No active game session. Controls disabled.')
        : _actions.unavailableReason;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        key: const PageStorageKey('camera-suite'),
        padding: const EdgeInsets.all(12),
        children: [
          if (reason != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(reason, style: TextStyle(color: EdnaTheme.danger)),
            ),
          _panel(tr('Camera'), Icons.photo_camera, [
            _button(
              tr('Camera suite'),
              Icons.photo_camera,
              GameAction.cameraSuite,
            ),
            _button(tr('Free camera'), Icons.videocam, GameAction.freeCamera),
            _button(
              tr('Hide / show HUD'),
              Icons.hide_image,
              GameAction.freeCameraHud,
            ),
            _button(tr('Quit camera'), Icons.close, GameAction.quitCamera),
            _button(
              tr('Previous vanity'),
              Icons.chevron_left,
              GameAction.vanityPrevious,
            ),
            _button(
              tr('Next vanity'),
              Icons.chevron_right,
              GameAction.vanityNext,
            ),
          ]),
          _panel(tr('Lens & speed'), Icons.camera, [
            _button(tr('Zoom in'), Icons.zoom_in, GameAction.cameraZoomIn),
            _button(tr('Zoom out'), Icons.zoom_out, GameAction.cameraZoomOut),
            _button(
              tr('F-stop +'),
              Icons.add_circle_outline,
              GameAction.cameraFStopUp,
            ),
            _button(
              tr('F-stop −'),
              Icons.remove_circle_outline,
              GameAction.cameraFStopDown,
            ),
            _button(tr('Faster'), Icons.fast_forward, GameAction.cameraFaster),
            _button(tr('Slower'), Icons.fast_rewind, GameAction.cameraSlower),
          ]),
          _panel(tr('Move (one nudge per tap)'), Icons.open_with, [
            _button(
              tr('Forward'),
              Icons.arrow_upward,
              GameAction.cameraForward,
            ),
            _button(
              tr('Backward'),
              Icons.arrow_downward,
              GameAction.cameraBackward,
            ),
            _button(tr('Left'), Icons.arrow_back, GameAction.cameraLeft),
            _button(tr('Right'), Icons.arrow_forward, GameAction.cameraRight),
            _button(
              tr('Up'),
              Icons.keyboard_double_arrow_up,
              GameAction.cameraUp,
            ),
            _button(
              tr('Down'),
              Icons.keyboard_double_arrow_down,
              GameAction.cameraDown,
            ),
          ]),
          _panel(tr('Turn (one nudge per tap)'), Icons.threesixty, [
            _button(tr('Pitch up'), Icons.north, GameAction.cameraPitchUp),
            _button(tr('Pitch down'), Icons.south, GameAction.cameraPitchDown),
            _button(tr('Yaw left'), Icons.west, GameAction.cameraYawLeft),
            _button(tr('Yaw right'), Icons.east, GameAction.cameraYawRight),
            _button(
              tr('Roll left'),
              Icons.rotate_left,
              GameAction.cameraRollLeft,
            ),
            _button(
              tr('Roll right'),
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
