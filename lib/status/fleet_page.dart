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

/// The ships of the player and where they are, and the modules in storage:
/// the ships from the Frontier Companion API (see `CapiService`), or as far
/// as the journal tells while nobody is logged in there.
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
    if (s.status == CapiStatus.loading && s.updated == null && fleet.isEmpty) {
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
              'which reads the journal to see all your ships.',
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
        // Without Frontier only what the journal says is in storage.
        if (s.ships.isEmpty && fleet.ships.isNotEmpty)
          _StoredShips(ships: fleet.ships, onShowSystem: onShowSystem)
        else if (s.status != CapiStatus.notLoggedIn)
          _Ships(state: s, stored: fleet.ships, onShowSystem: onShowSystem),
        if (fleet.modules.isNotEmpty)
          _StoredModules(modules: fleet.modules, onShowSystem: onShowSystem),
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
  const _Ships({required this.state, required this.stored, this.onShowSystem});

  final CapiState state;

  /// What the journal adds: bounties on a ship, its transfer.
  final List<StoredShip> stored;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final ships = state.ships;
    final known = {for (final s in stored) s.id: s};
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
                if (!ship.current && (known[ship.id]?.hot ?? false))
                  tr('(hot)'),
              ].join(' '),
            ),
            subtitle: Text(
              ship.current
                  ? tr('Current ship')
                  : [
                      if (known[ship.id]?.inTransit ?? false) tr('in transit'),
                      ?ship.station,
                      ?ship.system,
                      // The time from where the ship still is.
                      if (known[ship.id] case final s?
                          when s.system == ship.system)
                        ?_transfer(s),
                    ].join(' · '),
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

/// How long [ship] takes to be brought here; `null` if not known, or if it is
/// on its way.
String? _transfer(final StoredShip ship) {
  final seconds = ship.transferSeconds;
  if (seconds == null || ship.inTransit) return null;
  final m = (seconds / 60).ceil();
  return tr('transfer {time}', {
    'time': m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min',
  });
}

/// The ships in storage, as the journal tells.
class _StoredShips extends StatelessWidget {
  const _StoredShips({required this.ships, this.onShowSystem});

  final List<StoredShip> ships;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) => EdnaPanel(
    key: const ValueKey('stored-ships'),
    title: tr('Stored ships'),
    children: [
      for (final s in [
        ...ships,
      ]..sort((a, b) => (a.system ?? '').compareTo(b.system ?? '')))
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
                : [?s.station, ?s.system, ?_transfer(s)].join(' · '),
          ),
          trailing: s.value == null ? null : Text(formatCredits(s.value!)),
          onTap: s.system == null || onShowSystem == null
              ? null
              : () => onShowSystem!(s.system!),
        ),
    ],
  );
}

/// The modules in storage, as the journal tells.
class _StoredModules extends StatelessWidget {
  const _StoredModules({required this.modules, this.onShowSystem});

  final List<StoredModule> modules;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) => EdnaPanel(
    key: const ValueKey('stored-modules'),
    title: tr('Stored modules'),
    children: [
      for (final m in [
        ...modules,
      ]..sort((a, b) => (a.system ?? '').compareTo(b.system ?? '')))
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
          trailing: m.value == null ? null : Text(formatCredits(m.value!)),
          onTap: m.system == null || onShowSystem == null
              ? null
              : () => onShowSystem!(m.system!),
        ),
    ],
  );
}
