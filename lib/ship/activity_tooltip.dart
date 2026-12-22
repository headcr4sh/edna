import 'package:edna/l10n/numbers.dart' show formatLightYears, formatNumber;
import 'package:edna/l10n/tr.dart';
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/ship/activity_fit.dart' show ActivityFit, ActivityLocation;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/pilot_widgets.dart' show GaugeCircle;
import 'package:material_ui/material_ui.dart';

/// Tells over [child] which [activity] is chosen, how well the ship suits it
/// and what would help, and how well the [location] does, if that matters.
/// Without a [fit], only the activity.
class ActivityTooltip extends StatelessWidget {
  const ActivityTooltip({
    super.key,
    required this.activity,
    required this.fit,
    this.location,
    required this.child,
  });

  final PilotActivity activity;
  final ActivityFit? fit;
  final ActivityLocation? location;
  final Widget child;

  static String _percent(final double score) => '${(score * 100).round()} %';

  String get _suitability => activity == PilotActivity.cruising
      ? tr('Any ship will do.')
      : tr('Suitability of the loadout');

  String get _disclaimer => location == null
      ? tr('Estimated by E.D.N.A. from the fitted modules.')
      : tr('Estimated by E.D.N.A. from the fitted modules and the position.');

  /// How far it is to where the activity takes place, if that is a drawback.
  String? get _way => switch (location) {
    final l? when l.score < 1 =>
      tr('{distance} from {place}, about {jumps} jumps', {
        'distance': formatLightYears(l.distance),
        'place': l.place,
        'jumps': formatNumber(l.jumps),
      }),
    _ => null,
  };

  /// Cruising needs nothing, so there is nothing to estimate either.
  bool get _estimated => activity != PilotActivity.cruising;

  @override
  Widget build(final BuildContext context) {
    final fit = this.fit;
    return RawTooltip(
      semanticsTooltip: [
        '${tr('Current activity')}: ${activity.label}',
        if (fit != null) ...[
          '$_suitability ${_percent(fit.score)}',
          for (final (label, score) in fit.styles) '$label: ${_percent(score)}',
          if (fit.hints.isNotEmpty) ...[fit.hintsFor, ...fit.hints],
          if (location case final l?) '${tr('Location')}: ${_percent(l.score)}',
          ?_way,
          if (_estimated) _disclaimer,
        ],
      ].join('\n'),
      ignorePointer: true,
      hoverDelay: const Duration(milliseconds: 350),
      positionDelegate: (p) => positionDependentBox(
        size: p.overlaySize,
        childSize: p.tooltipSize,
        target: p.target,
        verticalOffset: p.targetSize.height / 2,
        preferBelow: true,
      ),
      tooltipBuilder: (context, animation) => FadeTransition(
        opacity: animation,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Material(
            color: EdnaTheme.panelBg,
            shape: EdnaTheme.panelShape(color: EdnaTheme.orange, holo: false),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: _content(context),
            ),
          ),
        ),
      ),
      child: child,
    );
  }

  Widget _content(final BuildContext context) {
    final fit = this.fit;
    const secondary = TextStyle(
      color: EdnaTheme.textMediumEmphasis,
      fontSize: EdnaTheme.fontSmall,
    );
    const body = TextStyle(
      color: EdnaTheme.textHighEmphasis,
      fontSize: EdnaTheme.fontBody,
    );
    final head = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Current activity'), style: secondary),
        Text(
          activity.label,
          style: TextStyle(
            color: EdnaTheme.orange,
            fontSize: EdnaTheme.fontLarge,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (fit != null) Text(_suitability, style: secondary),
      ],
    );
    if (fit == null) return head;
    Widget rated(final String label, final double score) => Row(
      spacing: 24,
      children: [
        Expanded(child: Text(label, style: body)),
        Text(
          _percent(score),
          style: EdnaTheme.numbers(
            color: EdnaTheme.orange,
            fontSize: EdnaTheme.fontBody,
          ),
        ),
      ],
    );
    return IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 14,
            children: [
              GaugeCircle(
                fraction: fit.score,
                color: EdnaTheme.orange,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _percent(fit.score),
                      style: EdnaTheme.numbers(
                        color: EdnaTheme.orange,
                        fontSize: EdnaTheme.fontSmall,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: head),
            ],
          ),
          if (fit.styles.isNotEmpty) const SizedBox(height: 10),
          for (final (label, score) in fit.styles) rated(label, score),
          if (fit.hints.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(fit.hintsFor, style: secondary),
            for (final hint in fit.hints)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  const Text('•', style: body),
                  Expanded(child: Text(hint, style: body)),
                ],
              ),
          ],
          if (location case final l?) ...[
            const SizedBox(height: 10),
            rated(tr('Location'), l.score),
            if (_way case final way?) Text(way, style: secondary),
          ],
          if (_estimated) ...[
            const SizedBox(height: 10),
            Text(
              _disclaimer,
              style: secondary.copyWith(fontSize: EdnaTheme.fontTiny),
            ),
          ],
        ],
      ),
    );
  }
}
