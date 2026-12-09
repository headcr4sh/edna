import 'package:edna/commander/commander.dart' show PowerplayPledge;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/powerplay/faction_text.dart';
import 'package:edna/powerplay/powerplay_tracker.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Powerplay: the commander's pledge with the merits of the session, the
/// Powerplay state of the current system, and its minor factions. See
/// `PowerplayTracker`.
class PowerplayPage extends StatelessWidget {
  const PowerplayPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => PowerplayView(
          state: session.powerplay,
          pledge: session.cmdr?.powerplay,
        ),
      ),
    );
  }
}

/// What a Powerplay state means, in a line; `null` for states without one.
String? _stateHint(final String state) => switch (state) {
  'Unoccupied' => tr(
    'No power holds the system. Powers acquire it with merits earned here.',
  ),
  'Exploited' => tr(
    'Held, but weakly: it relies on a nearby Fortified system or Stronghold.',
  ),
  'Fortified' => tr('Held firmly; supports the Exploited systems around it.'),
  'Stronghold' => tr(
    'The firmest hold; supports the Exploited systems in a wide range.',
  ),
  _ => null,
};

/// The name of a kind of conflict between factions.
String _conflictName(final String type) => switch (type) {
  'war' => tr('War'),
  'civilwar' => tr('Civil war'),
  'election' => tr('Election'),
  _ => type,
};

class PowerplayView extends StatelessWidget {
  const PowerplayView({super.key, required this.state, this.pledge});

  final PowerplayState state;

  /// The power the commander is pledged to, `null` if none.
  final PowerplayPledge? pledge;

  @override
  Widget build(final BuildContext context) {
    final system = state.system;
    return ListView(
      key: const PageStorageKey('powerplay'),
      padding: const EdgeInsets.all(12),
      children: [
        _pledge(context),
        if (system == null)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr(
                'The system you are in is not known yet. Jump, or start the '
                'game: who holds it shows here.',
              ),
              key: const ValueKey('powerplay-no-system'),
              textAlign: TextAlign.center,
            ),
          )
        else ...[
          _system(context, system),
          if (state.recent.isNotEmpty) _recent(context),
          if (system.factions.isNotEmpty) _factions(context, system),
        ],
      ],
    );
  }

  Widget _pledge(final BuildContext context) {
    final p = pledge;
    final text = Theme.of(context).textTheme;
    return EdnaPanel(
      key: const ValueKey('powerplay-pledge'),
      title: tr('Your pledge'),
      children: [
        if (p == null)
          Text(
            tr('Not pledged to a power.'),
            key: const ValueKey('powerplay-unpledged'),
          )
        else ...[
          Text(p.power, style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            [
              if (p.rank != null)
                tr('Rank {rank}', {'rank': formatNumber(p.rank!)}),
              if (p.merits != null)
                tr('{merits} merits', {'merits': formatNumber(p.merits!)}),
              if (p.timePledged != null)
                tr('pledged for {time}', {
                  'time': formatDuration(p.timePledged!),
                }),
            ].join('  ·  '),
          ),
        ],
        if (state.sessionMerits != 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              tr('{merits} merits this session', {
                'merits': formatNumber(state.sessionMerits),
              }),
              key: const ValueKey('powerplay-session-merits'),
              style: TextStyle(
                color: EdnaTheme.orange,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }

  /// Whether [power] is the one of the commander.
  bool _mine(final String? power) => power != null && power == pledge?.power;

  Widget _system(final BuildContext context, final SystemPolitics s) {
    final text = Theme.of(context).textTheme;
    final small = text.bodySmall;
    final stateName = s.powerplayState;
    final holder = s.controllingPower;
    final reinforce = s.reinforcement ?? 0;
    final undermine = s.undermining ?? 0;
    return EdnaPanel(
      key: const ValueKey('powerplay-system'),
      title: s.system,
      trailing: stateName == null
          ? null
          : Text(
              powerplayStateName(stateName),
              key: const ValueKey('powerplay-state'),
              style: TextStyle(
                color: EdnaTheme.orange,
                fontWeight: FontWeight.bold,
              ),
            ),
      children: [
        if (!s.hasPowerplay)
          Text(
            tr('No power is present in this system.'),
            key: const ValueKey('powerplay-none'),
          )
        else ...[
          Text(
            holder == null
                ? tr('Not held by any power')
                : tr('Held by {power}', {'power': holder}),
            key: const ValueKey('powerplay-holder'),
            style: text.titleSmall?.copyWith(
              color: _mine(holder) ? EdnaTheme.ok : null,
            ),
          ),
          if (pledge != null && holder != null)
            Text(
              _mine(holder)
                  ? tr('Your power: reinforce it to keep and strengthen it.')
                  : tr('Another power: undermining it weakens its hold.'),
              key: const ValueKey('powerplay-advice'),
              style: small,
            ),
          if (stateName != null && _stateHint(stateName) != null)
            Text(_stateHint(stateName)!, style: small),
          if (s.controlProgress case final progress?) ...[
            const SizedBox(height: 8),
            Text(
              tr('Control progress: {percent}', {
                'percent': '${(progress * 100).toStringAsFixed(1)} %',
              }),
            ),
            const SizedBox(height: 2),
            LinearProgressIndicator(
              key: const ValueKey('powerplay-progress'),
              value: progress.clamp(0, 1).toDouble(),
              minHeight: 6,
              color: progress < 0 ? EdnaTheme.danger : EdnaTheme.orange,
              backgroundColor: EdnaTheme.panelBorder.withValues(alpha: 0.3),
            ),
          ],
          if (reinforce > 0 || undermine > 0) ...[
            const SizedBox(height: 8),
            _tugOfWar(context, reinforce, undermine),
          ],
          if (s.conflictProgress.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr('Acquisition progress'), style: text.titleSmall),
            for (final e
                in (s.conflictProgress.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value))))
              _bar(
                context,
                key: ValueKey('powerplay-conflict-${e.key}'),
                label: e.key,
                value: e.value,
                trailing: '${(e.value * 100).toStringAsFixed(1)} %',
                highlight: _mine(e.key),
              ),
          ],
          if (s.powers.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr('Powers present'), style: text.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in s.powers)
                  Chip(
                    key: ValueKey('powerplay-power-$p'),
                    label: Text(p),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(
                      color: _mine(p) ? EdnaTheme.ok : EdnaTheme.panelBorder,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  /// Reinforcement against undermining of the cycle, as one split bar.
  Widget _tugOfWar(
    final BuildContext context,
    final int reinforce,
    final int undermine,
  ) {
    final all = reinforce + undermine;
    return Column(
      key: const ValueKey('powerplay-tug'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Reinforced: {merits}', {'merits': formatNumber(reinforce)}),
                style: TextStyle(color: EdnaTheme.ok),
              ),
            ),
            Text(
              tr('Undermined: {merits}', {'merits': formatNumber(undermine)}),
              style: TextStyle(color: EdnaTheme.danger),
            ),
          ],
        ),
        const SizedBox(height: 2),
        LinearProgressIndicator(
          value: all == 0 ? 0.5 : reinforce / all,
          minHeight: 6,
          color: EdnaTheme.ok,
          backgroundColor: EdnaTheme.danger,
        ),
        Text(
          tr('Merits of this cycle'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _bar(
    final BuildContext context, {
    required final Key key,
    required final String label,
    required final double value,
    required final String trailing,
    final bool highlight = false,
    final IconData? icon,
    final String? note,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: EdnaTheme.orange),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: highlight ? EdnaTheme.ok : null,
                  fontWeight: highlight ? FontWeight.bold : null,
                ),
              ),
            ),
            Text(trailing),
          ],
        ),
        const SizedBox(height: 2),
        LinearProgressIndicator(
          value: value.clamp(0, 1).toDouble(),
          minHeight: 4,
          color: highlight ? EdnaTheme.ok : EdnaTheme.orange,
          backgroundColor: EdnaTheme.panelBorder.withValues(alpha: 0.3),
        ),
        if (note != null)
          Text(note, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );

  Widget _recent(final BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return EdnaPanel(
      key: const ValueKey('powerplay-recent'),
      title: tr('Latest merits'),
      children: [
        for (final g in state.recent)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Text(_time(g.at), style: small),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(g.system ?? '', overflow: TextOverflow.ellipsis),
                ),
                Text(
                  '${g.merits > 0 ? '+' : ''}${formatNumber(g.merits)}',
                  style: TextStyle(
                    color: g.merits < 0 ? EdnaTheme.danger : EdnaTheme.ok,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _factions(final BuildContext context, final SystemPolitics s) {
    final small = Theme.of(context).textTheme.bodySmall;
    return EdnaPanel(
      key: const ValueKey('powerplay-factions'),
      title: tr('Factions'),
      children: [
        for (final f in s.factions)
          _bar(
            context,
            key: ValueKey('faction-${f.name}'),
            label: f.name,
            // The faction controlling the system.
            icon: f.name == s.controllingFaction ? Icons.star : null,
            value: f.influence,
            trailing: '${(f.influence * 100).toStringAsFixed(1)} %',
            note: [
              ?f.allegiance,
              ?f.government,
              if (f.active.isNotEmpty)
                f.active.map(factionStateName).join(', ')
              else if (f.state case final state?)
                factionStateName(state),
              if (f.pending.isNotEmpty)
                tr('pending: {states}', {
                  'states': f.pending.map(factionStateName).join(', '),
                }),
              ?f.happiness,
              if (f.myReputation case final rep? when rep != 0)
                tr('your reputation {value}', {
                  'value': rep.toStringAsFixed(0),
                }),
            ].join('  ·  '),
          ),
        if (s.conflicts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(tr('Conflicts'), style: Theme.of(context).textTheme.titleSmall),
          for (final c in s.conflicts)
            Padding(
              key: ValueKey('conflict-${c.first.name}'),
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_conflictName(c.type)}'
                    '${c.status == 'pending' ? ' (${tr('pending')})' : ''}: '
                    '${c.first.name} ${c.first.wonDays} : '
                    '${c.second.wonDays} ${c.second.name}',
                  ),
                  if ([?c.first.stake, ?c.second.stake] case final stakes
                      when stakes.isNotEmpty)
                    Text(
                      tr('At stake: {stakes}', {'stakes': stakes.join(', ')}),
                      style: small,
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  static String _time(final DateTime at) {
    final l = at.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:'
        '${l.minute.toString().padLeft(2, '0')}';
  }
}
