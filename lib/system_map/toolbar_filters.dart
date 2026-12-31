import 'dart:math' as math;

import 'package:edna/l10n/tr.dart';
import 'package:edna/widgets/hud_filter_panel.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

/// A button in the toolbar of the system map with a [HudFilterPanel] of
/// [filters] above it. The filters are asked for again whenever
/// [listenable] changes.
class ToolbarFilters extends StatefulWidget {
  const ToolbarFilters({
    super.key,
    required this.listenable,
    required this.filters,
  });

  final Listenable listenable;
  final List<Widget> Function() filters;

  @override
  State<ToolbarFilters> createState() => _ToolbarFiltersState();
}

class _ToolbarFiltersState extends State<ToolbarFilters> {
  final _menu = OverlayPortalController();

  @override
  Widget build(final BuildContext context) =>
      OverlayPortal.overlayChildLayoutBuilder(
        controller: _menu,
        overlayChildBuilder: (final context, final info) {
          const gap = 8.0, margin = 12.0;
          final button = MatrixUtils.transformRect(
            info.childPaintTransform,
            Offset.zero & info.childSize,
          );
          final size = info.overlaySize;
          final width = math.min(320.0, math.max(0.0, size.width - 2 * margin));
          return Stack(
            children: [
              ModalBarrier(onDismiss: _menu.hide),
              Positioned(
                left: (button.center.dx - width / 2).clamp(
                  margin,
                  math.max(margin, size.width - margin - width),
                ),
                width: width,
                top: margin,
                bottom: math.max(margin, size.height - button.top + gap),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape):
                          _menu.hide,
                    },
                    child: FocusScope(
                      autofocus: true,
                      child: ListenableBuilder(
                        listenable: widget.listenable,
                        builder: (_, _) => HudFilterPanel(
                          onClose: _menu.hide,
                          children: widget.filters(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        child: IconButton(
          tooltip: tr('Filters'),
          icon: const Icon(Icons.filter_list),
          onPressed: _menu.toggle,
        ),
      );
}
