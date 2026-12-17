import 'dart:math' as math;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/dark_mount.dart' show DarkMountKeys, displayKeyCount;
import 'package:edna/input/display_keys.dart';
import 'package:edna/input/lamp_array.dart' show LampArray;
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:material_ui/material_ui.dart';

/// The display keys of the Dark Mount as E.D.N.A. paints them, from the
/// game's status file now, whether a keyboard is there or not: tap one to
/// choose what it shows.
class DisplayKeysPreview extends StatelessWidget {
  const DisplayKeysPreview({super.key});

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      PlayerJournal(),
      EdnaAppSettings(),
      HudColors(),
    ]),
    builder: (final context, _) {
      final faces = DarkMountKeys.instance.faces;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: LayoutBuilder(
          builder: (final context, final constraints) {
            final side = math.min(
              96.0,
              (constraints.maxWidth - 3 * 8) / (displayKeyCount / 2),
            );
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < faces.length; i++)
                  if (i == displayKeyCount ~/ 2) ...[
                    const SizedBox(width: double.infinity, height: 0),
                    _key(context, i, faces[i], side),
                  ] else
                    _key(context, i, faces[i], side),
              ],
            );
          },
        ),
      );
    },
  );

  Widget _key(
    final BuildContext context,
    final int i,
    final DisplayKeyFace face,
    final double side,
  ) => PopupMenuButton<DisplayKeyFunction>(
    key: ValueKey('dark-mount-key-$i'),
    tooltip: face.function.action == null
        ? face.function.title
        : '${face.function.title}: ${face.function.action!.label}',
    initialValue: face.function,
    onSelected: (final f) => EdnaAppSettings().setDarkMountKey(i, f),
    itemBuilder: (_) => [
      for (final f in DisplayKeyFunction.values)
        PopupMenuItem(
          key: ValueKey('dark-mount-key-$i-${f.name}'),
          value: f,
          child: Text(
            f.action == null || f == DisplayKeyFunction.none
                ? f.title
                : '${f.title} · ${tr('press: {action}', {'action': f.action!.label})}',
          ),
        ),
    ],
    child: ClipRRect(
      borderRadius: BorderRadius.circular(side * .1),
      child: SizedBox.square(
        dimension: side,
        child: CustomPaint(painter: DisplayKeyPainter(face)),
      ),
    ),
  );
}

/// A keyboard with lamps around its edge, as E.D.N.A. lights one with
/// LampArray: the keys in the colour of the HUD and, while the player looks
/// at danger, a red light running around the edge (see
/// [LampArray.alarmColour]).
class EdgeAlarmPreview extends StatefulWidget {
  const EdgeAlarmPreview({super.key});

  @override
  State<EdgeAlarmPreview> createState() => _EdgeAlarmPreviewState();
}

class _EdgeAlarmPreviewState extends State<EdgeAlarmPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _lap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void dispose() {
    _lap.dispose();
    super.dispose();
  }

  void _toggle() => setState(() {
    if (_lap.isAnimating) {
      _lap.stop();
      _lap.value = 0;
    } else {
      _lap.repeat();
    }
  });

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 3.2,
          child: ListenableBuilder(
            listenable: Listenable.merge([_lap, HudColors()]),
            builder: (final context, _) => CustomPaint(
              painter: _EdgePainter(
                HudColors().accent,
                _lap.isAnimating ? _lap.value : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('lamp-array-preview-danger'),
          onPressed: _toggle,
          icon: Icon(_lap.isAnimating ? Icons.stop : Icons.warning_amber),
          label: Text(
            _lap.isAnimating ? tr('Stop the preview') : tr('Preview danger'),
          ),
        ),
      ],
    ),
  );
}

class _EdgePainter extends CustomPainter {
  _EdgePainter(this.accent, this.phase);

  final Color accent;

  /// Where the head of the running light is, `null` when calm.
  final double? phase;

  @override
  void paint(final Canvas canvas, final Size size) {
    final body = (Offset.zero & size).deflate(6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, const Radius.circular(8)),
      Paint()..color = const Color(0xFF101010),
    );
    // The keys: rows of small squares in the HUD colour, calm in danger too.
    const rows = 6, columns = 22;
    final keys = body.deflate(14);
    final w = keys.width / columns, h = keys.height / rows;
    final key = Paint()..color = accent.withValues(alpha: .75);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              keys.left + c * w,
              keys.top + r * h,
              w,
              h,
            ).deflate(math.min(w, h) * .15),
            const Radius.circular(2),
          ),
          key,
        );
      }
    }
    // The edge: lamps on the way around, placed as LampArray places them.
    const lamps = 64;
    final centre = body.center;
    final edge = body.deflate(3);
    for (var i = 0; i < lamps; i++) {
      final angle = 2 * math.pi * i / lamps - math.pi;
      final dx = math.cos(angle), dy = math.sin(angle);
      final t = math.min(
        dx == 0 ? double.infinity : (edge.width / 2) / dx.abs(),
        dy == 0 ? double.infinity : (edge.height / 2) / dy.abs(),
      );
      final at = centre + Offset(dx * t, dy * t);
      final p = phase;
      final colour = p == null
          ? accent
          : Color(LampArray.alarmColour(p - i / lamps));
      canvas.drawCircle(at, 3, Paint()..color = colour);
    }
  }

  @override
  bool shouldRepaint(final _EdgePainter old) =>
      old.phase != phase || old.accent != accent;
}
