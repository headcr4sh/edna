import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/input_bindings.dart' show InputPreset;
import 'package:edna/input/device_lights.dart' show DeviceLights, LightPreview;
import 'package:edna/input/display_keys.dart';
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Two rows of display keys, aligned with the four columns of the numpad.
class DisplayKeysPreview extends StatelessWidget {
  const DisplayKeysPreview({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([EdnaActions(), EdnaAppSettings()]),
    builder: (context, _) {
      final settings = EdnaAppSettings();
      final keys = settings.darkMountKeys;
      final preset = EdnaActions().localBindings?.preset;
      return Column(
        children: [
          for (var row = 0; row < 2; row++)
            Expanded(
              child: Row(
                children: [
                  for (var i = 4 * row; i < 4 * row + 4; i++)
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Padding(
                            padding: const EdgeInsets.all(1),
                            child: _DisplayKey(
                              key: ValueKey('dark-mount-key-$i'),
                              index: i,
                              function: settings.darkMountKeysOn
                                  ? keys[i]
                                  : null,
                              preset: preset,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _DisplayKey extends StatelessWidget {
  const _DisplayKey({
    super.key,
    required this.index,
    required this.function,
    required this.preset,
  });

  final int index;
  final DisplayKeyFunction? function;
  final InputPreset? preset;

  String get _hint => tr(
    'In Elite Dangerous under Options → Controls, assign a key with or without Shift, Ctrl, Alt or Win.',
  );

  @override
  Widget build(BuildContext context) {
    final current = function;
    final radius = BorderRadius.circular(4);
    if (current == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: radius,
          border: Border.all(color: Colors.white30),
        ),
      );
    }
    final binding = current.assignment(preset);
    return PopupMenuButton<DisplayKeyFunction>(
      tooltip: [
        [current.title, ?binding.label].join(' · '),
        if (binding.shortcut == null) _hint,
      ].join('\n'),
      constraints: const BoxConstraints(minWidth: 350, maxWidth: 456),
      initialValue: current,
      onSelected: (f) {
        final settings = EdnaAppSettings();
        if (settings.darkMountKeysOn && f.assignment(preset).shortcut != null) {
          settings.setDarkMountKey(index, f);
        }
      },
      itemBuilder: (context) => [
        for (final f in DisplayKeyFunction.values) _item(f),
      ],
      child: ClipRRect(
        borderRadius: radius,
        child: current == DisplayKeyFunction.none
            ? DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: EdnaTheme.orange),
                  borderRadius: radius,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Icon(Icons.add, color: EdnaTheme.orange),
                ),
              )
            : CustomPaint(painter: DisplayKeyPainter(current)),
      ),
    );
  }

  PopupMenuItem<DisplayKeyFunction> _item(DisplayKeyFunction f) {
    final (:shortcut, :label) = f.assignment(preset);
    final enabled = shortcut != null;
    final colour = enabled ? null : Colors.grey;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Row(
        children: [
          f.menuIcon(enabled ? EdnaTheme.orange : Colors.grey),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(f.title, style: TextStyle(color: colour)),
          ),
          const SizedBox(width: 12),
          if (f.bindingName != null)
            Expanded(
              flex: 2,
              child: Text(
                label ?? '—',
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: enabled ? EdnaTheme.orange : colour,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
    return PopupMenuItem(
      key: ValueKey('dark-mount-key-$index-${f.name}'),
      value: f,
      enabled: enabled,
      child: enabled ? row : Tooltip(message: _hint, child: row),
    );
  }
}

/// Run the same effects as the game on the connected Dark Mount.
class LightEffectPreviews extends StatefulWidget {
  const LightEffectPreviews({super.key});

  @override
  State<LightEffectPreviews> createState() => _LightEffectPreviewsState();
}

class _LightEffectPreviewsState extends State<LightEffectPreviews> {
  final _lights = DeviceLights.lampArray;
  LightPreview? _running;

  @override
  void dispose() {
    if (_running != null) _lights.preview(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 16, 12),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        _effect(LightPreview.danger, Icons.warning_amber, tr('Preview danger')),
        _effect(
          LightPreview.jump,
          Icons.rocket_launch_outlined,
          tr('Preview jump'),
        ),
      ],
    ),
  );

  Widget _effect(LightPreview effect, IconData icon, String label) {
    final active = _running == effect;
    return OutlinedButton.icon(
      key: ValueKey('lamp-array-preview-${effect.name}'),
      onPressed: () {
        setState(() => _running = active ? null : effect);
        _lights.preview(_running);
      },
      icon: Icon(active ? Icons.stop : icon),
      label: Text(active ? tr('Stop the preview') : label),
    );
  }
}
