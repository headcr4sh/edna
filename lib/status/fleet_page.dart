import 'package:edna/l10n/dates.dart';
import 'package:edna/fleet/fleet_tracker.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// What the Frontier Companion API knows and the journal does not: all the
/// ships of the player and where they are, the fleet carrier, the community
/// goals. See `CapiService`.
class FleetPage extends StatelessWidget {
  const FleetPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => FleetView(
          state: session.capi ?? const CapiState(),
          fleet: session.fleet,
          onShowSystem: showSystemOnGalaxyMap,
        ),
      ),
    );
  }
}

class FleetView extends StatelessWidget {
  const FleetView({
    super.key,
    required this.state,
    this.fleet = const FleetState(),
    this.onShowSystem,
  });

  final CapiState state;

  /// What the journal knows about stored ships and modules.
  final FleetState fleet;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final s = state;
    if (s.status == CapiStatus.loading && s.updated == null) {
      return const EliteSpinner(size: 80);
    }
    return ListView(
      key: const PageStorageKey('fleet'),
      padding: const EdgeInsets.all(12),
      children: [
        if (s.status == CapiStatus.notLoggedIn)
          _Hint(
            key: const ValueKey('capi-login'),
            text: tr(
              'Log in at Frontier in the settings of the E.D.N.A. instance '
              'which reads the journal to see all your ships, your fleet '
              'carrier and the community goals.',
            ),
          ),
        if (s.status == CapiStatus.unavailable)
          _Hint(
            key: const ValueKey('capi-unavailable'),
            text: tr(
              'The Frontier Companion API does not answer at the moment; '
              'what is shown may be out of date.',
            ),
          ),
        if (!fleet.isEmpty) _Stored(fleet: fleet, onShowSystem: onShowSystem),
        if (s.status != CapiStatus.notLoggedIn) ...[
          _Ships(state: s, onShowSystem: onShowSystem),
          _Carrier(state: s, onShowSystem: onShowSystem),
          _Goals(goals: s.goals),
        ],
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({super.key, required this.text});

  final String text;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: TextStyle(color: EdnaTheme.label)),
  );
}

class _Ships extends StatelessWidget {
  const _Ships({required this.state, this.onShowSystem});

  final CapiState state;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final ships = state.ships;
    final total = ships.fold<int>(0, (a, s) => a + (s.value ?? 0));
    return EdnaPanel(
      key: const ValueKey('fleet-ships'),
      title: tr('Ships'),
      trailing: total == 0
          ? null
          : Text(
              formatCredits(total),
              style: TextStyle(color: EdnaTheme.label),
            ),
      children: [
        if (ships.isEmpty)
          Text(
            tr('No ships known yet.'),
            style: TextStyle(color: EdnaTheme.label),
          ),
        for (final ship in ships)
          ListTile(
            key: ValueKey('ship-${ship.id}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              ship.current ? Icons.rocket_launch : Icons.rocket_outlined,
              color: ship.current ? EdnaTheme.ok : null,
            ),
            title: Text(
              [
                shipTypeName(ship.type),
                if (ship.name != null && ship.name!.isNotEmpty)
                  '"${ship.name}"',
                if (ship.ident != null && ship.ident!.isNotEmpty) ship.ident,
              ].join(' '),
            ),
            subtitle: Text(
              ship.current
                  ? tr('Current ship')
                  : [?ship.station, ?ship.system].join(' · '),
            ),
            trailing: ship.value == null
                ? null
                : Text(formatCredits(ship.value!)),
            onTap: ship.system == null || onShowSystem == null || ship.current
                ? null
                : () => onShowSystem!(ship.system!),
          ),
      ],
    );
  }
}

class _Carrier extends StatelessWidget {
  const _Carrier({required this.state, this.onShowSystem});

  final CapiState state;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final c = state.carrier;
    if (c == null) {
      return EdnaPanel(
        key: const ValueKey('fleet-carrier'),
        title: tr('Fleet carrier'),
        children: [
          Text(
            state.noCarrier
                ? tr('You do not own a fleet carrier.')
                : state.status == CapiStatus.unavailable
                ? tr(
                    'Whether you own a fleet carrier cannot be determined: '
                    'the Frontier Companion API does not answer.',
                  )
                : tr('Whether you own a fleet carrier is not known yet.'),
            style: TextStyle(color: EdnaTheme.label),
          ),
        ],
      );
    }
    Widget line(final String label, final String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: EdnaTheme.label)),
          ),
          Text(value),
        ],
      ),
    );
    return EdnaPanel(
      key: const ValueKey('fleet-carrier'),
      title: [?c.name, c.callsign].join(' · '),
      trailing: c.system == null || onShowSystem == null
          ? null
          : IconButton(
              tooltip: tr('Show on galaxy map'),
              icon: const Icon(Icons.travel_explore),
              onPressed: () => onShowSystem!(c.system!),
            ),
      children: [
        if (c.system != null) line(tr('System'), c.system!),
        if (c.fuel != null) line(tr('Tritium'), '${formatNumber(c.fuel!)} t'),
        if (c.balance != null) line(tr('Balance'), formatCredits(c.balance!)),
        if (c.reserved != null)
          line(tr('Reserved'), formatCredits(c.reserved!)),
        if (c.freeSpace != null)
          line(tr('Free space'), '${formatNumber(c.freeSpace!)} t'),
        if (c.dockingAccess != null)
          line(tr('Docking access'), switch (c.dockingAccess) {
            'all' => tr('Everyone'),
            'none' => tr('Nobody'),
            'friends' => tr('Friends'),
            'squadron' => tr('Squadron'),
            'squadronfriends' => tr('Squadron & friends'),
            final other => other!,
          }),
        if (c.state != null && c.state != 'normalOperation')
          line(tr('State'), c.state!),
      ],
    );
  }
}

class _Goals extends StatelessWidget {
  const _Goals({required this.goals});

  final List<CapiGoal> goals;

  @override
  Widget build(final BuildContext context) => EdnaPanel(
    key: const ValueKey('fleet-goals'),
    title: tr('Community goals'),
    children: [
      if (goals.isEmpty)
        Text(
          tr('No community goals known.'),
          style: TextStyle(color: EdnaTheme.label),
        ),
      for (final g in goals)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.flag_outlined),
          title: Text(g.title),
          subtitle: Text(
            [
              ?g.station,
              ?g.system,
              if (g.tier != null) tr('tier {tier}', {'tier': '${g.tier}'}),
              if (g.contribution != null)
                tr('your contribution {n}', {
                  'n': formatNumber(g.contribution!),
                }),
              if (g.percentile != null)
                tr('top {n} %', {'n': '${g.percentile}'}),
              if (g.expiry != null)
                tr('ends {date}', {'date': formatDate(g.expiry!)}),
            ].join(' · '),
          ),
        ),
    ],
  );
}

String _transferTime(final int seconds) {
  final m = (seconds / 60).ceil();
  return m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min';
}

/// Ships and modules in storage, as the journal tells.
class _Stored extends StatelessWidget {
  const _Stored({required this.fleet, this.onShowSystem});

  final FleetState fleet;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final ships = [...fleet.ships]
      ..sort((a, b) => (a.system ?? '').compareTo(b.system ?? ''));
    final modules = [...fleet.modules]
      ..sort((a, b) => (a.system ?? '').compareTo(b.system ?? ''));
    return Column(
      children: [
        if (ships.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('stored-ships'),
            title: tr('Stored ships'),
            children: [
              for (final s in ships)
                ListTile(
                  key: ValueKey('stored-ship-${s.id}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    s.inTransit ? Icons.local_shipping : Icons.rocket_outlined,
                  ),
                  title: Text(
                    [
                      shipTypeName(s.type),
                      if (s.name != null) '"${s.name}"',
                      if (s.hot) tr('(hot)'),
                    ].join(' '),
                  ),
                  subtitle: Text(
                    s.inTransit
                        ? tr('in transit')
                        : [
                            ?s.station,
                            ?s.system,
                            if (s.transferSeconds != null)
                              tr('transfer {time}', {
                                'time': _transferTime(s.transferSeconds!),
                              }),
                          ].join(' · '),
                  ),
                  trailing: s.value == null
                      ? null
                      : Text(formatCredits(s.value!)),
                  onTap: s.system == null || onShowSystem == null
                      ? null
                      : () => onShowSystem!(s.system!),
                ),
            ],
          ),
        if (modules.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('stored-modules'),
            title: tr('Stored modules'),
            children: [
              for (final m in modules)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    m.engineered ? Icons.build : Icons.memory,
                    color: m.engineered ? EdnaTheme.orange : null,
                  ),
                  title: Text(m.hot ? '${m.name} ${tr('(hot)')}' : m.name),
                  subtitle: Text(
                    m.inTransit
                        ? tr('in transit')
                        : [?m.station, ?m.system].join(' · '),
                  ),
                  trailing: m.value == null
                      ? null
                      : Text(formatCredits(m.value!)),
                  onTap: m.system == null || onShowSystem == null
                      ? null
                      : () => onShowSystem!(m.system!),
                ),
            ],
          ),
      ],
    );
  }
}
