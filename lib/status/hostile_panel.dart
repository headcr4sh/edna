import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/l10n/dates.dart';

import 'package:edna/hostile/hostile_commands.dart';
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Why [reason] made a commander hostile, in the language of the app.
String hostileReasonText(final HostileReason reason) => switch (reason) {
  HostileReason.killedUnlawfully => tr(
    'Destroyed your ship, and the game recorded it as a crime',
  ),
  HostileReason.interdictedAndKilled => tr(
    'Interdicted you and destroyed your ship',
  ),
  HostileReason.repeatedKills => tr('Destroyed your ship more than once'),
  HostileReason.repeatedAttacks => tr(
    'Committed crimes against you more than once',
  ),
};

String _when(final DateTime at) => formatDateTime(at);

/// One hostile commander: why, since when, where last met; and a button to
/// clear them.
class HostilePanel extends StatelessWidget {
  const HostilePanel({super.key, required this.hostile, this.nearby = false});

  final HostileCommander hostile;

  /// Whether they were noticed in the current system lately.
  final bool nearby;

  @override
  Widget build(final BuildContext context) => EdnaPanel(
    title: tr('Hostile commander'),
    trailing: TextButton.icon(
      key: ValueKey('hostile-clear-${commanderKey(hostile.name)}'),
      onPressed: () => HostileCommands.instance.clear(hostile.name),
      icon: const Icon(Icons.remove_moderator_outlined, size: 18),
      label: Text(tr('Clear')),
    ),
    children: [
      ListTile(
        dense: true,
        leading: Icon(
          Icons.gpp_maybe_outlined,
          color: nearby ? EdnaTheme.danger : EdnaTheme.warn,
        ),
        title: Text(hostileReasonText(hostile.reason)),
        subtitle: Text(
          [
            tr('since {time}', {'time': _when(hostile.since)}),
            if (nearby) tr('in this system now'),
            if (!nearby && hostile.lastSeen != null)
              tr('last met {time}', {'time': _when(hostile.lastSeen!)}),
            ?hostile.lastSystem,
            ?hostile.ship,
          ].join(' · '),
        ),
      ),
      Text(
        tr(
          'E.D.N.A. counts a commander as hostile only if the journal '
          'shows more than an accident: they destroyed your ship and '
          'the game recorded a crime, they interdicted you and then '
          'destroyed your ship, or they did either on separate '
          'occasions. Your wing and fights you started do not count. '
          'The list stays on your own devices and is never uploaded.',
        ),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textMediumEmphasis),
      ),
    ],
  );
}
