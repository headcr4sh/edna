import 'package:edna/l10n/dates.dart';
import 'dart:async' show unawaited;

import 'package:edna/hostile/hostile_commands.dart';
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/commander_details_page.dart'
    show openCommanderDetails;
import 'package:edna/status/session_storage.dart';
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

/// Opens the list of hostile commanders.
Future<void> openHostileCommanders(final BuildContext context) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => const HostileCommandersPage()));

/// The commanders E.D.N.A. counts as hostile, each of them to be cleared.
class HostileCommandersPage extends StatelessWidget {
  const HostileCommandersPage({super.key});

  Future<void> _clearAll(final BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Clear all hostile commanders?')),
        content: Text(
          tr(
            'What happened so far no longer counts. A commander is only '
            'listed again if they attack you anew.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            key: const ValueKey('hostile-clear-all-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(tr('Clear all')),
          ),
        ],
      ),
    );
    if (sure == true) await HostileCommands.instance.clearAll();
  }

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final hostiles = session.hostiles.hostiles;
        final near = {
          for (final h in session.hostiles.inRange(DateTime.now()))
            commanderKey(h.name),
        };
        return Scaffold(
          appBar: AppBar(
            title: Text(tr('Hostile commanders')),
            actions: [
              if (hostiles.isNotEmpty)
                TextButton(
                  key: const ValueKey('hostile-clear-all'),
                  onPressed: () => _clearAll(context),
                  child: Text(tr('Clear all')),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (hostiles.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(tr('No hostile commanders.')),
                ),
              for (final h in hostiles)
                HostilePanel(
                  key: ValueKey('hostile-${commanderKey(h.name)}'),
                  hostile: h,
                  nearby: near.contains(commanderKey(h.name)),
                  onOpen: () =>
                      unawaited(openCommanderDetails(context, h.name)),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  tr(
                    'E.D.N.A. counts a commander as hostile only if the journal '
                    'shows more than an accident: they destroyed your ship and '
                    'the game recorded a crime, they interdicted you and then '
                    'destroyed your ship, or they did either on separate '
                    'occasions. Your wing and fights you started do not count. '
                    'The list stays on your own devices and is never uploaded.',
                  ),
                  style: TextStyle(color: EdnaTheme.textMediumEmphasis),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One hostile commander: why, since when, where last met; and a button to
/// clear them.
class HostilePanel extends StatelessWidget {
  const HostilePanel({
    super.key,
    required this.hostile,
    this.nearby = false,
    this.onOpen,
  });

  final HostileCommander hostile;

  /// Whether they were noticed in the current system lately.
  final bool nearby;

  /// Opens their details; `null` on the details page itself.
  final VoidCallback? onOpen;

  @override
  Widget build(final BuildContext context) => EdnaPanel(
    title: onOpen == null
        ? tr('Hostile commander')
        : tr('CMDR {name}', {'name': hostile.name}),
    trailing: TextButton.icon(
      key: ValueKey('hostile-clear-${commanderKey(hostile.name)}'),
      onPressed: () => HostileCommands.instance.clear(hostile.name),
      icon: const Icon(Icons.remove_moderator_outlined, size: 18),
      label: Text(tr('Clear')),
    ),
    children: [
      ListTile(
        dense: true,
        onTap: onOpen,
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
    ],
  );
}
