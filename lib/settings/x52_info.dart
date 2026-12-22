import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/widgets/hud_section.dart' show HudSectionHeading;
import 'package:material_ui/material_ui.dart';

/// Opens [X52InfoDialog].
class X52InfoButton extends StatelessWidget {
  const X52InfoButton({super.key});

  @override
  Widget build(final BuildContext context) => TextButton.icon(
    key: const ValueKey('x52-info'),
    icon: const Icon(Icons.info_outline, size: 18),
    label: Text(tr('Info')),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => const X52InfoDialog(),
    ),
  );
}

/// All that E.D.N.A. does with the X52, in one place: what the display
/// shows when, the lights, the mode selector, ministick and pinkie switch,
/// and whose work it uses.
class X52InfoDialog extends StatelessWidget {
  const X52InfoDialog({super.key});

  Widget _section(
    final BuildContext context,
    final IconData icon,
    final String title,
    final List<String> paragraphs, {
    final List<String> bullets = const [],
  }) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HudSectionHeading(icon: icon, title: title),
          const SizedBox(height: 6),
          for (final p in paragraphs)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(p, style: style),
            ),
          for (final b in bullets)
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: style?.copyWith(color: EdnaTheme.orange)),
                  Expanded(child: Text(b, style: style)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(final BuildContext context) => AlertDialog(
    title: Text(tr('The X52 with E.D.N.A.')),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section(
              context,
              Icons.monitor_outlined,
              tr('Display'),
              [tr('The display shows the first of these that applies:')],
              bullets: [
                tr(
                  'Jump in 5s during the FSD countdown, then Jumping: ETA 13s '
                  'with the estimated flight time remaining. The destination '
                  'is shown below.',
                ),
                tr(
                  '> DOCKING or > AUTODOCK with the estimated landing time '
                  'remaining in MM:SS. During manual docking, !LANDING GEAR! '
                  'alternates with the countdown while the gear is up.',
                ),
                tr(
                  'The pad number is always shown. Where the entrance layout '
                  'is known, [R←→G] means red lights on the left and green on '
                  'the right when flying in. The next line shows the pad’s '
                  "clock position and depth, such as 6 o'clock near, using "
                  'the EDDI pad table.',
                ),
                tr(
                  'The greeting when the stick is connected, and the ships '
                  'when you switch them.',
                ),
                tr('The station, while docked.'),
                tr('The star system, otherwise.'),
              ],
            ),
            _section(context, Icons.schedule, tr('Clock and backlight'), [
              tr(
                'The clock and the date show the time as E.D.N.A. shows it, '
                'the game\'s or this device\'s, the same in every mode. The '
                'brightness of the display and how long it stays lit after a '
                'change are set per mode.',
              ),
            ]),
            _section(context, Icons.lightbulb_outline, tr('Lights'), [
              tr(
                'Each mode has its own colours for the buttons. They flash '
                'red while the game reports danger, an interdiction, '
                'overheating, or low oxygen or health on foot.',
              ),
            ]),
            _section(
              context,
              Icons.tune,
              tr('Mode selector'),
              [
                tr(
                  'Each mode of the stick has its own page; the page of the '
                  'mode selected on the stick opens first. Point at a callout '
                  'to find its control on the drawing.',
                ),
                tr(
                  'In each mode the selector can set combat mode, analysis '
                  'mode or the FSS. E.D.N.A. presses the toggles of the game '
                  'only when the cockpit differs, and only in the ship or '
                  'SRV, with no panel or map open and not in a jump.',
                ),
              ],
              bullets: [
                tr(
                  'Modes 1 and 3 are set at once. The wheel passes mode 2 '
                  'between them, so mode 2 is set only once it rests there.',
                ),
                tr(
                  'It is set again when you board the ship or SRV, enter or '
                  'leave supercruise, jump, dock or undock. In between, what '
                  'you set with the keys of the game stands.',
                ),
                tr(
                  'The FSS opens only in supercruise: elsewhere its mode is '
                  'analysis mode, and the FSS opens on entering supercruise. '
                  'The SRV has no FSS.',
                ),
              ],
            ),
            _section(
              context,
              Icons.mouse_outlined,
              tr('Ministick and pinkie switch'),
              [
                tr(
                  'Per mode, the ministick can move the pointer, and the '
                  'pinkie switch can hold Shift, for bindings with Shift in '
                  'the game, and light SHIFT on the display.',
                ),
              ],
            ),
            _section(
              context,
              Icons.unfold_more,
              tr('Wheels below the display'),
              [
                tr(
                  'Per mode, the two wheels of the X52 Pro can control E.D.N.A.:',
                ),
              ],
              bullets: [
                tr(
                  'Left wheel: turning it down switches to the next activity, '
                  'up to the one before. Quick notches are counted and the '
                  'activity changes once, half a second after the last; the '
                  'display names it for 3 seconds. Its click stays with the '
                  'stick, which switches between its clock and stopwatch.',
                ),
                tr(
                  'Right wheel: turning it up makes the background of the '
                  'overlay more opaque, down less, from 30 to 100 %; the '
                  'display shows the new value for 2 seconds. A click '
                  'switches the debug view of the overlay on or off.',
                ),
              ],
            ),
            _section(context, Icons.favorite_outline, tr('Credits'), [
              tr(
                'How the stick is driven: libx52 by Nirenjan Krishnan. Where '
                'the landing pads are: EDDI. How long docking is granted: the '
                'Elite Dangerous Wiki.',
              ),
            ]),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(tr('Close')),
      ),
    ],
  );
}
