import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/galaxy_map/view/map_options.dart';
import 'package:edna/l10n/numbers.dart' show formatDecimal;
import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

extension on MapOption {
  String get label => switch (this) {
    MapOption.starFar => tr('Z-Far'),
    MapOption.starNear => tr('Z-Near'),
    MapOption.fieldOfView => tr('Vertical FOV'),
    MapOption.starScale => tr('Star size'),
    MapOption.starSizeVariation => tr('Size variation'),
    MapOption.starDistanceFalloff => tr('Size falloff'),
    MapOption.starOpacityFalloff => tr('Opacity falloff'),
    MapOption.gridExtent => tr('Grid extent'),
    MapOption.guideRadius => tr('Guide radius'),
    MapOption.maxGuideLength => tr('Max guide length'),
    MapOption.guideWidth => tr('Guide width'),
    MapOption.textScale => tr('Text size'),
  };

  String format(double value) {
    final number = formatDecimal(value, digits: value.abs() < .1 ? 3 : 2);
    return switch (this) {
      MapOption.starNear ||
      MapOption.starFar ||
      MapOption.guideRadius ||
      MapOption.maxGuideLength => tr('{ly} ly', {'ly': number}),
      MapOption.fieldOfView => '$number°',
      MapOption.guideWidth => '$number px',
      _ => '$number×',
    };
  }
}

/// Live preview while dragging. Commit only on release or reset.
class GalaxyOptionsPanel extends StatelessWidget {
  const GalaxyOptionsPanel({
    super.key,
    required this.anchor,
    required this.options,
    required this.onChanged,
    required this.onCommit,
    required this.onClose,
  });

  final Alignment anchor;
  final GalaxyMapOptions options;
  final ValueChanged<GalaxyMapOptions> onChanged;
  final VoidCallback onCommit;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: anchor,
      child: Material(
        color: theme.colorScheme.surface.withValues(alpha: 0.96),
        shape: const HudBorder(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(Icons.tune, size: 20),
                ),
                Expanded(
                  child: Text(
                    tr('Map options'),
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.restart_alt),
                  tooltip: tr('Reset to defaults'),
                  onPressed: options.isDefault
                      ? null
                      : () {
                          onChanged(const GalaxyMapOptions());
                          onCommit();
                        },
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: tr('Close'),
                  onPressed: onClose,
                ),
              ],
            ),
            EdnaTheme.rowDivider,
            Flexible(
              child: SliderTheme(
                data: theme.sliderTheme.copyWith(
                  activeTrackColor: theme.colorScheme.primary,
                  inactiveTrackColor: theme.colorScheme.primary.withValues(
                    alpha: .24,
                  ),
                  trackHeight: 2,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 13,
                  ),
                  tickMarkShape: SliderTickMarkShape.noTickMark,
                ),
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final option in MapOption.values) ...[
                        if (option == MapOption.starFar)
                          _section(theme, tr('Camera')),
                        if (option == MapOption.starScale)
                          _section(theme, tr('Stars')),
                        if (option == MapOption.gridExtent)
                          _section(theme, tr('Grid and labels')),
                        _slider(theme, option),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(ThemeData theme, String name) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Row(
      children: [
        Text(
          name,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.primary,
            letterSpacing: .8,
          ),
        ),
        const SizedBox(width: 8),
        const Expanded(child: Divider(height: EdnaTheme.line)),
      ],
    ),
  );

  Widget _slider(ThemeData theme, MapOption option) {
    final value = options[option];
    final label = option.label;
    final hint = switch (option) {
      MapOption.fieldOfView => tr(
        'Scales the visible height at the same camera distance.',
      ),
      MapOption.starOpacityFalloff => tr(
        'Negative values dim nearby stars. Positive values dim distant stars.',
      ),
      _ => null,
    };
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(label, style: theme.textTheme.bodyMedium),
                  ),
                  if (hint != null)
                    Tooltip(
                      message: hint,
                      child: const Padding(
                        padding: EdgeInsets.only(left: 5),
                        child: Icon(Icons.info_outline, size: 14),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              option.format(value),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SizedBox(
          height: 30,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(width: 1, height: 10, color: theme.colorScheme.outline),
              Semantics(
                label: label,
                child: Slider(
                  key: ValueKey(option),
                  min: -1,
                  max: 1,
                  divisions: 200,
                  value: option.positionOf(value),
                  semanticFormatterCallback: (v) =>
                      option.format(option.valueAt(v)),
                  onChanged: (v) =>
                      onChanged(options.withValue(option, option.valueAt(v))),
                  onChangeEnd: (_) => onCommit(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
