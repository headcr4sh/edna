import 'dart:math' as math;

import 'package:edna/app_settings.dart';
import 'package:edna/input/dark_mount_layout.dart';
import 'package:edna/input/device_lights.dart' show DeviceLight;
import 'package:edna/input/lamp_array.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/settings/dark_mount_preview.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

String _hex(int rgb) =>
    '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Edit the saved colours by hardware ID. During a preview, only the frame
/// LEDs follow the animation and colour editing is paused.
class DarkMountLightsEditor extends StatefulWidget {
  const DarkMountLightsEditor({
    super.key,
    required this.device,
    required this.layout,
    required this.preview,
  });

  final LampArrayDevice device;
  final DarkMountLayout layout;
  final ValueListenable<DeviceLight?>? preview;

  @override
  State<DarkMountLightsEditor> createState() => _DarkMountLightsEditorState();
}

class _DarkMountLightsEditorState extends State<DarkMountLightsEditor> {
  final settings = EdnaAppSettings();
  int? selected;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final locked = widget.preview != null;
      final palette = settings.darkMountPalette;
      final colour = palette.contains(selected) ? selected : null;
      final colours = settings.darkMountColours;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xff100f0e),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white12),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) => _board(
                  constraints.maxWidth,
                  colours,
                  locked ? null : colour,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Opacity(
              opacity: locked ? .4 : 1,
              child: Wrap(
                spacing: 5,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final rgb in palette)
                    _Swatch(
                      key: ValueKey('dark-mount-colour-$rgb'),
                      rgb: rgb,
                      selected: rgb == colour,
                      onTap: locked
                          ? null
                          : () => setState(() => selected = rgb),
                    ),
                  IconButton(
                    key: const ValueKey('dark-mount-colour-add'),
                    tooltip: tr('Add colour'),
                    icon: const Icon(Icons.add),
                    onPressed: locked
                        ? null
                        : () async {
                            final rgb = await showDialog<int>(
                              context: context,
                              builder: (_) => _ColourDialog(colour ?? 0xffffff),
                            );
                            if (rgb == null ||
                                !mounted ||
                                widget.preview != null) {
                              return;
                            }
                            settings.darkMountPalette = {
                              ...settings.darkMountPalette,
                              rgb,
                            }.toList();
                            setState(() => selected = rgb);
                          },
                  ),
                  IconButton(
                    key: const ValueKey('dark-mount-colour-delete'),
                    icon: const Icon(Icons.delete_outline),
                    tooltip: tr('Remove selected colour from palette'),
                    onPressed: locked || colour == null
                        ? null
                        : () {
                            settings.darkMountPalette = [...palette]
                              ..remove(colour);
                            setState(() => selected = null);
                          },
                  ),
                  if (colour != null)
                    Text(
                      _hex(colour),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _board(double width, Map<int, int> colours, int? selected) {
    final lamps = widget.device.lamps;
    if (lamps.isEmpty) return const SizedBox.shrink();
    final count = widget.device.lampCount;
    final span = math.max(width, count > 100 ? 710.0 : 0.0);
    Widget button(LampPosition lamp, Rect rect, [String? legend]) =>
        Positioned.fromRect(
          rect: rect,
          child: _LampButton(
            key: ValueKey('dark-mount-led-${lamp.id}'),
            lamp: lamp,
            preview: lamp.edge ? widget.preview : null,
            legend: legend,
            isoEnter: lamp.id == 98 && rect.height > rect.width,
            rgb: colours[lamp.id] ?? 0,
            onTap: selected == null
                ? null
                : () => settings.setDarkMountColour(lamp.id, selected),
          ),
        );

    final double height;
    final List<Widget> buttons;
    if (widget.device.knownLayout) {
      final layout = widget.layout.lamps;
      const main = DarkMountLayout.mainWidth + DarkMountLayout.gap;
      const pad = DarkMountLayout.padWidth + DarkMountLayout.gap;
      final hasPad = count == DarkMountLayout.fullCount;
      final unit = span / (DarkMountLayout.mainWidth + (hasPad ? pad : 0) + 1);
      height = (DarkMountLayout.height + 1) * unit;
      // Use the reported frame positions to place the detachable numpad.
      final padStart = lamps
          .where((l) => l.id >= DarkMountLayout.mainCount)
          .firstOrNull;
      final left = padStart != null && padStart.x < lamps.first.x;
      buttons = [
        if (hasPad)
          Positioned(
            left: ((left ? 0 : main) + 1.25) * unit,
            top: .76 * unit,
            width: 4 * unit,
            height: 1.92 * unit,
            child: const DisplayKeysPreview(),
          ),
      ];
      for (final lamp in lamps) {
        final slot = layout[lamp.id];
        if (slot == null) continue;
        final isPad = lamp.id >= DarkMountLayout.mainCount;
        final offset = isPad ? (left ? 0 : main) : (left ? pad : 0);
        buttons.add(
          button(
            lamp,
            Rect.fromLTWH(
              (slot.x + .5 + offset) * unit,
              (slot.y + .5) * unit,
              slot.width * unit,
              slot.height * unit,
            ),
            slot.legend,
          ),
        );
      }
    } else {
      // Preserve direct LampArray positioning on unrecognised revisions.
      final xs = lamps.map((l) => l.x), ys = lamps.map((l) => l.y);
      final left = xs.reduce(math.min), top = ys.reduce(math.min);
      final dx = xs.reduce(math.max) - left, dy = ys.reduce(math.max) - top;
      final scale =
          (span - 48) / math.max(1.0, math.max(dx.toDouble(), dy * 2.4));
      height = dy * scale + 48;
      final side = (span / 33).clamp(16.0, 40.0);
      buttons = [
        for (final lamp in lamps)
          button(
            lamp,
            Rect.fromCenter(
              center: Offset(
                (span - dx * scale) / 2 + (lamp.x - left) * scale,
                24 + (lamp.y - top) * scale,
              ),
              width: side,
              height: side,
            ),
          ),
      ];
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: span,
        height: height,
        child: Stack(children: buttons),
      ),
    );
  }
}

class _LampButton extends StatelessWidget {
  const _LampButton({
    super.key,
    required this.lamp,
    required this.preview,
    required this.legend,
    required this.isoEnter,
    required this.rgb,
    required this.onTap,
  });

  final LampPosition lamp;
  final ValueListenable<DeviceLight?>? preview;
  final String? legend;
  final bool isoEnter;
  final int rgb;
  final VoidCallback? onTap;

  Widget _edgeDot([DeviceLight? frame]) {
    final shown = frame?.lampColour(lamp.id, isEdge: true) ?? rgb;
    final colour = Color(0xff000000 | shown);
    final strength = frame?.edge?.strength ?? 1.0;
    return FractionallySizedBox(
      widthFactor: .46,
      heightFactor: .46,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colour,
          shape: BoxShape.circle,
          // Keep the saved LED's outline even when a pulse reaches black.
          border: Border.all(color: rgb == 0 ? Colors.white38 : Colors.white24),
          boxShadow: [
            if (shown != 0)
              BoxShadow(
                color: colour.withValues(alpha: .42 * strength),
                blurRadius: 6,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (preview case final frames?) {
      return ValueListenableBuilder(
        valueListenable: frames,
        builder: (_, frame, _) => _edgeDot(frame),
      );
    }
    final colour = Color(0xff000000 | rgb);
    final border = rgb == 0 ? Colors.white38 : colour;
    final ink = Color.lerp(colour, Colors.white, .75);
    final (label, arrow) = switch (legend) {
      '↑' => (null, Icons.arrow_upward),
      '←' => (null, Icons.arrow_back),
      '↓' => (null, Icons.arrow_downward),
      '→' => (null, Icons.arrow_forward),
      'Bild↑' => ('Bild', Icons.arrow_upward),
      'Bild↓' => ('Bild', Icons.arrow_downward),
      _ => (legend, null),
    };
    final led = tr('LED {id} · {colour}', {'id': lamp.id, 'colour': _hex(rgb)});
    final side = BorderSide(color: border, width: 1.5);
    final radius = BorderRadius.circular(5);
    final button = Tooltip(
      message: legend == null || arrow != null ? led : '$legend · $led',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: Colors.white24,
          borderRadius: BorderRadius.circular(5),
          child: lamp.edge
              ? _edgeDot()
              : Container(
                  margin: const EdgeInsets.all(2),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: ShapeDecoration(
                    shape: isoEnter
                        ? _IsoEnter(side: side)
                        : RoundedRectangleBorder(
                            borderRadius: radius,
                            side: side,
                          ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        colour.withValues(alpha: .35),
                        colour.withValues(alpha: .12),
                      ],
                    ),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (label != null)
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                          if (arrow != null) Icon(arrow, color: ink, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
    // The lower left corner belongs to the neighbouring key.
    if (!isoEnter) return button;
    return ClipPath(
      clipper: const ShapeBorderClipper(shape: _IsoEnter()),
      child: button,
    );
  }
}

/// ISO Return spans two rows. Its upper arm is a quarter key wider.
class _IsoEnter extends RoundedRectangleBorder {
  const _IsoEnter({super.side});

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    const radius = Radius.circular(5);
    final top = Rect.fromLTRB(
      rect.left,
      rect.top,
      rect.right,
      rect.center.dy - 2,
    );
    final stem = Rect.fromLTRB(
      rect.left + rect.width / 6,
      rect.top,
      rect.right,
      rect.bottom,
    );
    return Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(top, radius)),
      Path()..addRRect(RRect.fromRectAndRadius(stem, radius)),
    );
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    canvas.drawPath(getOuterPath(rect.deflate(side.width / 2)), side.toPaint());
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.rgb,
    required this.selected,
    required this.onTap,
  });

  final int rgb;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(0xff000000 | rgb);
    return Tooltip(
      message: _hex(rgb),
      child: Semantics(
        selected: selected,
        button: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? EdnaTheme.orange : Colors.transparent,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Material(
              color: color,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(3),
                side: const BorderSide(color: Colors.white30),
              ),
              child: InkWell(
                onTap: onTap,
                child: SizedBox.square(
                  dimension: 26,
                  child: selected
                      ? Icon(
                          Icons.check,
                          size: 20,
                          color: color.computeLuminance() > .35
                              ? Colors.black
                              : Colors.white,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An exact RGB value can be entered directly or composed with the sliders.
class _ColourDialog extends StatefulWidget {
  const _ColourDialog(this.initial);
  final int initial;

  @override
  State<_ColourDialog> createState() => _ColourDialogState();
}

class _ColourDialogState extends State<_ColourDialog> {
  late int rgb = widget.initial;
  late final text = TextEditingController(text: _hex(rgb));
  bool valid = true;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Add colour')),
    content: SingleChildScrollView(
      child: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Color(0xff000000 | rgb),
                    border: Border.all(color: Colors.white30),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    key: const ValueKey('dark-mount-colour-hex'),
                    controller: text,
                    decoration: InputDecoration(hintText: tr('#RRGGBB')),
                    onChanged: (value) => setState(() {
                      final hex = value.trim().replaceFirst(RegExp('^#'), '');
                      valid = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex);
                      if (valid) rgb = int.parse(hex, radix: 16);
                    }),
                    onSubmitted: (_) {
                      if (valid) Navigator.pop(context, rgb);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _channel(tr('Red'), 16),
            _channel(tr('Green'), 8),
            _channel(tr('Blue'), 0),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancel')),
      ),
      TextButton(
        onPressed: valid ? () => Navigator.pop(context, rgb) : null,
        child: Text(tr('Save')),
      ),
    ],
  );

  Widget _channel(String name, int shift) {
    final channel = rgb >> shift & 255;
    return Row(
      children: [
        SizedBox(width: 62, child: Text(name)),
        Expanded(
          child: Slider(
            value: channel.toDouble(),
            max: 255,
            divisions: 255,
            activeColor: Color(0xff000000 | (255 << shift)),
            onChanged: (value) => setState(() {
              rgb = rgb & ~(255 << shift) | (value.round() << shift);
              text.text = _hex(rgb);
              valid = true;
            }),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text('$channel', textAlign: TextAlign.right),
        ),
      ],
    );
  }
}
