import 'dart:math' as math;

import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:material_ui/material_ui.dart';

/// Mode and camera controls share a row with the optional Orrery clock.
class SystemToolbar extends StatelessWidget {
  const SystemToolbar({
    super.key,
    required this.padding,
    required this.orrery,
    required this.onModeChanged,
    required this.onFit,
    this.extraTools = const [],
    this.colonyTools = const [],
    this.orbitTools = const [],
    this.clock,
    this.progress = 1,
  }) : assert(onFit != null || extraTools.length > 0 || colonyTools.length > 0);

  final EdgeInsets padding;
  final bool orrery;
  final ValueChanged<bool>? onModeChanged;
  final VoidCallback? onFit;
  final List<Widget> extraTools;
  final List<Widget> colonyTools;
  final List<Widget> orbitTools;
  final Widget? clock;
  final double progress;

  static const margin = 12.0;
  static const clearance = kMinInteractiveDimension + margin;
  static const _gap = 8.0;

  Widget _mode(bool value, IconData icon, String name) => IconButton(
    tooltip: name,
    isSelected: orrery == value,
    icon: Icon(icon),
    selectedIcon: Icon(icon, color: Colors.white),
    onPressed: () => onModeChanged!(value),
  );

  @override
  Widget build(BuildContext context) => Positioned(
    left: padding.left + margin,
    right: padding.right + margin,
    bottom: padding.bottom + margin,
    height: kMinInteractiveDimension,
    child: LayoutBuilder(builder: _row),
  );

  Widget _row(BuildContext context, BoxConstraints constraints) {
    // Budget for Fit, both Orrery tools and the clock with its reset button
    // in both modes so switching views never resizes the buttons.
    final buttons =
        extraTools.length +
        colonyTools.length +
        (onModeChanged == null ? 0 : 2) +
        (onFit == null ? 0 : 5);
    final hasGeneral =
        onFit != null || extraTools.isNotEmpty || orbitTools.isNotEmpty;
    final gaps =
        _gap *
        ((onModeChanged == null ? 0 : 1) +
            (onFit == null ? 0 : 1) +
            (hasGeneral && colonyTools.isNotEmpty ? 1 : 0));
    final width = math.min(
      kMinInteractiveDimension,
      math.max(0.0, constraints.maxWidth - gaps) / buttons,
    );
    Widget button(Widget item) => SizedBox(
      width: width,
      height: kMinInteractiveDimension,
      child: width < 36
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox.square(dimension: 36, child: item),
            )
          : item,
    );
    Widget group(List<Widget> items) => Material(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: .94),
      shape: const HudBorder(),
      child: Row(mainAxisSize: MainAxisSize.min, children: items),
    );
    return Row(
      children: [
        if (onModeChanged != null) ...[
          group([
            button(_mode(false, Icons.account_tree_outlined, tr('System Map'))),
            button(_mode(true, Icons.blur_circular, tr('Orrery'))),
          ]),
          const SizedBox(width: _gap),
        ],
        if (hasGeneral)
          IgnorePointer(
            ignoring: progress < 1,
            child: group([
              if (onFit != null)
                button(
                  IconButton(
                    tooltip: tr('Fit system'),
                    icon: const Icon(Icons.center_focus_strong),
                    onPressed: onFit,
                  ),
                ),
              // Grow each slot with the map transition, pushing Options along.
              for (final tool in orbitTools)
                SizedBox(
                  width: width * progress,
                  child: FittedBox(fit: BoxFit.scaleDown, child: button(tool)),
                ),
              for (final item in extraTools) button(item),
            ]),
          ),
        if (colonyTools.isNotEmpty) ...[
          if (hasGeneral) const SizedBox(width: _gap),
          IgnorePointer(
            ignoring: progress < 1,
            child: group([for (final item in colonyTools) button(item)]),
          ),
        ],
        if (clock case final selector?) ...[
          const SizedBox(width: _gap),
          Expanded(
            child: IgnorePointer(
              ignoring: progress < 1,
              child: Opacity(opacity: progress, child: selector),
            ),
          ),
        ],
      ],
    );
  }
}
