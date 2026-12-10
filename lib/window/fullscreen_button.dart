import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/hud_fx.dart' show HudVerticalRule;
import 'package:material_ui/material_ui.dart';

import 'fullscreen.dart';

/// App bar button that toggles fullscreen, where the window can be toggled
/// (Linux, Windows, and browsers that allow it); elsewhere it takes no room.
/// A rule sets it apart from the buttons before it: it changes the window,
/// not the app.
class FullscreenButton extends StatelessWidget {
  const FullscreenButton({super.key});

  @override
  Widget build(final BuildContext context) {
    if (!FullscreenKey.toggleSupported) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: FullscreenKey.isFullscreen,
      builder: (final context, final fullscreen, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HudVerticalRule(),
          IconButton(
            key: const ValueKey('fullscreen-button'),
            icon: Icon(fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
            tooltip: fullscreen ? tr('Exit fullscreen') : tr('Fullscreen'),
            onPressed: FullscreenKey.toggle,
          ),
        ],
      ),
    );
  }
}
