import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

import 'fullscreen.dart';

/// App bar button that toggles fullscreen, where the window can be toggled
/// (Linux, Windows, and browsers that allow it); elsewhere it takes no room.
class FullscreenButton extends StatelessWidget {
  const FullscreenButton({super.key});

  @override
  Widget build(final BuildContext context) {
    if (!FullscreenKey.toggleSupported) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: FullscreenKey.isFullscreen,
      builder: (final context, final fullscreen, _) => IconButton(
        key: const ValueKey('fullscreen-button'),
        icon: Icon(fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
        tooltip: fullscreen ? tr('Exit fullscreen') : tr('Fullscreen'),
        onPressed: FullscreenKey.toggle,
      ),
    );
  }
}
