import 'dart:math' as math;

import 'package:edna/exploration/geo_prediction.dart';
import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/exploration/survey_options.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/survey_tags.dart' show CuriosityText;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/hud_row.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

extension on BodyInterest {
  IconData get icon => switch (this) {
    BodyInterest.earthLike => Icons.public,
    BodyInterest.water => Icons.water_drop_outlined,
    BodyInterest.ammonia => Icons.science_outlined,
    BodyInterest.terraformable => Icons.landscape_outlined,
    BodyInterest.biological => Icons.biotech,
    BodyInterest.geological => Icons.landscape,
    BodyInterest.firstToMap => Icons.flag_outlined,
    BodyInterest.surfaceSignals => Icons.radar,
    BodyInterest.stars => Icons.star_outline,
  };

  String get label => switch (this) {
    BodyInterest.earthLike => tr('Earth-like world'),
    BodyInterest.water => tr('Water world'),
    BodyInterest.ammonia => tr('Ammonia world'),
    BodyInterest.terraformable => tr('Terraformable'),
    BodyInterest.biological => tr('Biological signals'),
    BodyInterest.geological => tr('Geological signals'),
    BodyInterest.firstToMap => tr('First to map'),
    BodyInterest.surfaceSignals => tr('Noteworthy surface signals'),
    BodyInterest.stars => tr('Stars'),
  };
}

extension on CuriosityKind {
  (String, String, String?) get measurement => switch (this) {
    CuriosityKind.extremeSpin => (
      '≥',
      '×',
      tr('Equatorial acceleration / gravity'),
    ),
    CuriosityKind.closeApproach => ('≤', 'km', tr('Surface gap')),
    CuriosityKind.giantSky => ('≥', '°', tr('Angular diameter')),
    CuriosityKind.ringEdge => ('≤', 'km', tr('Ring clearance')),
    CuriosityKind.fastOrbitAndRotation ||
    CuriosityKind.fastOrbit ||
    CuriosityKind.fastRotation => ('≤', 'h', null),
    CuriosityKind.eccentric ||
    CuriosityKind.eccentricLandable => ('≥', '', null),
    CuriosityKind.sideways => ('≤', '°', tr('Deviation from 90°')),
    CuriosityKind.nestedMoon => ('≥', '', tr('Planetary ancestors')),
    CuriosityKind.vastRings => ('≥', 'km', tr('Outer radius')),
    CuriosityKind.highGravity => ('≥', 'g', null),
    CuriosityKind.hotSurface => ('≥', 'K', null),
    CuriosityKind.tiny => ('<', 'km', tr('Radius')),
    _ => ('', '', null),
  };
}

enum _Submenu { bio, geo, stars, curiosities }

/// The list follows the toolbar, including when a filter changes its height.
class SurveyOptionsPanel extends StatefulWidget {
  const SurveyOptionsPanel({
    super.key,
    required this.button,
    required this.options,
    required this.onChanged,
    required this.onClose,
  });

  final Rect button;
  final SurveyOptions options;
  final ValueChanged<SurveyOptions> onChanged;
  final VoidCallback onClose;

  @override
  State<SurveyOptionsPanel> createState() => _SurveyOptionsPanelState();
}

class _SurveyOptionsPanelState extends State<SurveyOptionsPanel> {
  _Submenu? _submenu;

  void _back() => setState(() => _submenu = null);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      const margin = 12.0;
      final size = constraints.biggest;
      final width = math.min(336.0, math.max(0.0, size.width - 2 * margin));
      final left = (widget.button.center.dx - width / 2)
          .clamp(margin, math.max(margin, size.width - margin - width))
          .toDouble();
      final remaining = size.width - left - width - gap - margin;
      final sideBySide = remaining >= 360;
      final submenu = _submenu;
      final bottom = math.min(
        widget.button.top - gap,
        size.height - MediaQuery.viewInsetsOf(context).bottom - margin,
      );
      return Stack(
        children: [
          ModalBarrier(onDismiss: widget.onClose),
          Positioned(
            left: left,
            top: margin,
            bottom: math.max(margin, size.height - math.max(120, bottom)),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape):
                    submenu == null ? widget.onClose : _back,
              },
              child: FocusScope(
                autofocus: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: gap,
                  children: [
                    if (sideBySide || submenu == null) _panel(width: width),
                    if (submenu != null)
                      _panel(
                        width: sideBySide
                            ? math.min(
                                remaining,
                                submenu == _Submenu.bio ? 374.0 : 454.0,
                              )
                            : width,
                        submenu: submenu,
                        back: !sideBySide,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _panel({required double width, _Submenu? submenu, bool back = false}) {
    final theme = Theme.of(context);
    final main = submenu == null;
    final title = switch (submenu) {
      null => tr('Interesting bodies'),
      _Submenu.bio => BodyInterest.biological.label,
      _Submenu.geo => BodyInterest.geological.label,
      _Submenu.stars => BodyInterest.stars.label,
      _Submenu.curiosities => tr('Astronomical curiosities'),
    };
    return SizedBox(
      width: width,
      child: Material(
        key: ValueKey(main ? 'survey-options-main' : 'survey-options-submenu'),
        color: theme.colorScheme.surface.withValues(alpha: .96),
        shape: const HudBorder(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (back)
                  IconButton(
                    tooltip: tr('Back to exploration options'),
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _back,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(switch (submenu) {
                      null => Icons.tune,
                      _Submenu.bio => Icons.biotech,
                      _Submenu.geo => BodyInterest.geological.icon,
                      _Submenu.stars => BodyInterest.stars.icon,
                      _Submenu.curiosities => Icons.auto_awesome,
                    }, size: 20),
                  ),
                Expanded(child: EdnaHeading(title)),
                if (main)
                  IconButton(
                    tooltip: tr('Reset to defaults'),
                    icon: const Icon(Icons.restart_alt),
                    onPressed: widget.options.isDefault
                        ? null
                        : () => widget.onChanged(const SurveyOptions()),
                  ),
                IconButton(
                  tooltip: tr('Close'),
                  icon: const Icon(Icons.close),
                  onPressed: main || back ? widget.onClose : _back,
                ),
              ],
            ),
            EdnaTheme.rowGap,
            Flexible(
              child: SingleChildScrollView(
                key: ValueKey(submenu),
                primary: false,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: switch (submenu) {
                  null => _interests(),
                  _Submenu.bio => _biological(theme),
                  _Submenu.geo => Column(
                    children: [
                      for (final feature in GeoFeature.values)
                        _row(
                          tr(feature.entry.name),
                          BodyInterest.geological.icon,
                          widget.options.includesGeo(feature),
                          (on) => widget.onChanged(
                            widget.options.withGeo(feature, on),
                          ),
                        ),
                    ],
                  ),
                  _Submenu.stars => Column(
                    children: [
                      for (final type in StarInterest.values)
                        _row(
                          type.label == null
                              ? tr('Class {class}', {
                                  'class': type.codes.single,
                                })
                              : tr(type.label!),
                          BodyInterest.stars.icon,
                          widget.options.includesStar(type),
                          (on) => widget.onChanged(
                            widget.options.withStar(type, on),
                          ),
                        ),
                    ],
                  ),
                  _Submenu.curiosities => Column(
                    children: [
                      for (final kind in CuriosityKind.values) _curiosity(kind),
                    ],
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _interests() => Column(
    children: [
      for (final reason in BodyInterest.values)
        _row(
          reason.label,
          reason.icon,
          widget.options.includes(reason),
          (on) => widget.onChanged(widget.options.withInterest(reason, on)),
          submenu: switch (reason) {
            BodyInterest.biological => _Submenu.bio,
            BodyInterest.geological => _Submenu.geo,
            BodyInterest.stars => _Submenu.stars,
            _ => null,
          },
        ),
      EdnaTheme.rowGap,
      _row(
        tr('Astronomical curiosities'),
        Icons.auto_awesome,
        widget.options.curiosities.enabled,
        (on) => widget.onChanged(widget.options.withCuriosities(enabled: on)),
        submenu: _Submenu.curiosities,
      ),
    ],
  );

  Widget _row(
    String label,
    IconData icon,
    bool value,
    ValueChanged<bool> change, {
    _Submenu? submenu,
  }) => Row(
    children: [
      Expanded(
        child: HudRow(
          onTap: () => change(!value),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
            child: Row(
              children: [
                Icon(icon, size: 19),
                const SizedBox(width: 10),
                Expanded(child: Text(label)),
                HudToggle(value: value, shrinkWrap: true, onChanged: change),
              ],
            ),
          ),
        ),
      ),
      SizedBox(
        width: 40,
        child: submenu == null
            ? null
            : IconButton(
                tooltip: tr('Options for {category}', {'category': label}),
                icon: const Icon(Icons.chevron_right, size: 20),
                isSelected: _submenu == submenu,
                selectedIcon: const Icon(
                  Icons.chevron_right,
                  color: Colors.white,
                  size: 20,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(
                  () => _submenu = _submenu == submenu ? null : submenu,
                ),
              ),
      ),
    ],
  );

  Widget _biological(ThemeData theme) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        _bioLimit(
          key: const ValueKey('minimumBioSignalValue'),
          label: tr('Minimum predicted value per signal'),
          value: widget.options.minimumBioSignalValue,
          update: widget.options.withMinimumBioSignalValue,
        ),
        _bioLimit(
          key: const ValueKey(BodyInterest.biological),
          label: tr('Minimum predicted value per body'),
          value: widget.options.minimumBioValue,
          update: widget.options.withMinimumBioValue,
        ),
        Text(
          tr(
            'Only signals whose highest estimate meets the signal minimum count toward the body total. Bodies with incomplete predictions are always included.',
          ),
          style: theme.textTheme.bodySmall,
        ),
      ],
    ),
  );

  Widget _bioLimit({
    required Key key,
    required String label,
    required int value,
    required SurveyOptions Function(int) update,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      Text(label),
      _Limit(
        key: key,
        label: label,
        value: value.toDouble(),
        comparison: '≥',
        unit: 'CR',
        credits: true,
        accepts: (n) => n >= 0 && n == n.truncateToDouble(),
        onChanged: (n) => widget.onChanged(update(n.toInt())),
      ),
    ],
  );

  Widget _curiosity(CuriosityKind kind) {
    final rules = widget.options.curiosities;
    final (comparison, unit, description) = kind.measurement;
    final label = kind == CuriosityKind.eccentricLandable
        ? '${kind.label} (${tr('Landable')})'
        : kind.label;
    // Allow configuration while the entire category is switched off.
    final active = !rules.disabled.contains(kind);
    void change(bool on) {
      final disabled = {...rules.disabled};
      on ? disabled.remove(kind) : disabled.add(kind);
      widget.onChanged(widget.options.withCuriosities(disabled: disabled));
    }

    return Padding(
      key: ValueKey(kind),
      padding: const EdgeInsets.only(right: 10),
      child: Row(
        children: [
          Expanded(
            child: HudRow(
              onTap: () => change(!active),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                child: Row(
                  children: [
                    HudToggle(
                      value: active,
                      onChanged: change,
                      shrinkWrap: true,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label),
                          if (description != null && active)
                            Text(
                              description,
                              style: const TextStyle(
                                fontSize: EdnaTheme.fontSmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (active && kind.defaultThreshold != null)
            _Limit(
              label: label,
              comparison: comparison,
              unit: unit,
              value: rules.limit(kind),
              accepts: kind.accepts,
              onChanged: (n) => widget.onChanged(
                widget.options.withCuriosities(
                  thresholds: {...rules.thresholds, kind: n},
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Keep a decimal in progress editable. Commit on Enter or focus loss, so
/// typing a large radius never runs the orbital checks for each digit.
class _Limit extends StatefulWidget {
  const _Limit({
    super.key,
    required this.label,
    required this.value,
    required this.comparison,
    required this.unit,
    this.credits = false,
    required this.accepts,
    required this.onChanged,
  });
  final String label;
  final double value;
  final String comparison;
  final String unit;
  final bool credits;
  final bool Function(double) accepts;
  final ValueChanged<double> onChanged;

  @override
  State<_Limit> createState() => _LimitState();
}

class _LimitState extends State<_Limit> {
  late final _controller = TextEditingController(text: _formatted);
  final _focus = FocusNode();
  bool _invalid = false;

  String get _formatted => formatDecimal(widget.value, digits: 8);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_edit);
  }

  @override
  void didUpdateWidget(_Limit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _invalid = false;
      _controller.text = _formatted;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  double? _parse(String text) {
    var input = text.trim();
    // Credits are whole numbers. Accept pasted amounts with digit groups
    // without treating the same separator in an orbital period as thousands.
    if (widget.credits &&
        RegExp(
          r'^\d{1,3}([., \u202f\u00a0])\d{3}(?:\1\d{3})*$',
        ).hasMatch(input)) {
      input = input.replaceAll(RegExp(r'\D'), '');
    }
    final value = double.tryParse(input.replaceAll(',', '.'));
    return value != null && value.isFinite && widget.accepts(value)
        ? value
        : null;
  }

  void _edit() {
    if (_focus.hasFocus) {
      final number = widget.value;
      final raw = number.toString().replaceFirst(RegExp(r'\.0$'), '');
      _controller.value = TextEditingValue(
        text: raw,
        selection: TextSelection(baseOffset: 0, extentOffset: raw.length),
      );
    } else {
      final value = _parse(_controller.text);
      if (value != null && value != widget.value) widget.onChanged(value);
      _controller.text = _formatted;
      if (_invalid) setState(() => _invalid = false);
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(widget.comparison),
      const SizedBox(width: 5),
      SizedBox(
        width: 103,
        child: Semantics(
          label: widget.label,
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            keyboardType: TextInputType.numberWithOptions(
              decimal: !widget.credits,
            ),
            onTapOutside: (_) => _focus.unfocus(),
            textAlign: TextAlign.end,
            style: EdnaTheme.numbers(
              fontSize: EdnaTheme.fontBody,
              color: EdnaTheme.orange,
            ),
            decoration: InputDecoration(
              isDense: true,
              errorText: _invalid ? tr('Invalid value') : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 6,
              ),
            ),
            onChanged: (text) {
              final invalid = _parse(text) == null;
              if (_invalid != invalid) setState(() => _invalid = invalid);
            },
          ),
        ),
      ),
      const SizedBox(width: 4),
      SizedBox(
        width: 24,
        child: Text(
          widget.unit,
          style: const TextStyle(fontSize: EdnaTheme.fontSmall),
        ),
      ),
    ],
  );
}
