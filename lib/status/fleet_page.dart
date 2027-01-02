import 'package:edna/widgets/session_builder.dart';
import 'package:edna/fleet/fleet.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/edna_icons.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/ship/loadout_panel.dart';
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:material_ui/material_ui.dart';

/// The ships of the player and where they are, and the modules in storage:
/// what the journal and the Frontier Companion API say about them, combined
/// (see [Fleet]).
class FleetPage extends StatelessWidget {
  const FleetPage({super.key});

  @override
  Widget build(final BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SessionBuilder(
        shows: (s) => [s.capi, s.fleet],
        builder: (final context, session) => StreamBuilder(
          // Ships on their way arrive while nothing else happens.
          stream: Stream.periodic(const Duration(seconds: 30), (i) => i),
          builder: (final context, _) => FleetView(
            state: session.capi ?? const CapiState(),
            fleet: session.fleet,
            onShowSystem: showSystemOnGalaxyMap,
          ),
        ),
      ),
    );
  }
}

class FleetView extends StatelessWidget {
  const FleetView({
    super.key,
    required this.state,
    this.fleet = const Fleet(),
    this.onShowSystem,
  });

  /// Whether Frontier answers.
  final CapiState state;
  final Fleet fleet;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final s = state;
    if (s.status == CapiStatus.loading && fleet.isEmpty) {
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
        if (fleet.ships.isNotEmpty || s.status != CapiStatus.notLoggedIn)
          _Ships(ships: fleet.ships, onShowSystem: onShowSystem),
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
  const _Ships({required this.ships, this.onShowSystem});

  final List<OwnedShip> ships;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final now = DateTime.now();
    final total = ships.fold<int>(0, (a, s) => a + (s.value.shown ?? 0));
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
              !ship.current && ship.travelling(now)
                  ? Icons.local_shipping
                  : EdnaIcons.cobra,
              color: ship.current ? EdnaTheme.ok : null,
            ),
            title: Text(
              [
                shipTypeName(ship.type),
                if (ship.name.shown case final name?) '"$name"',
                ?ship.ident,
                if (ship.hot) tr('(hot)'),
              ].join(' '),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ship.current
                      ? tr('Current ship')
                      : [
                          if (ship.travelling(now)) tr('in transit'),
                          ?ship.station,
                          ?ship.system,
                          ?_transfer(ship, now),
                        ].join(' · '),
                ),
                for (final text in _contradictions(ship, now))
                  Text(
                    text,
                    key: ValueKey('contradiction-${ship.id}-$text'),
                    style: TextStyle(color: EdnaTheme.label),
                  ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (ship.value.shown case final value?)
                  Text(formatCredits(value)),
                const SizedBox(width: 12),
                // A tap on the disabled button must not reach the row, which
                // would leave for the map.
                GestureDetector(
                  onTap: ship.fitted ? null : () {},
                  excludeFromSemantics: true,
                  child: IconButton(
                    key: ValueKey('ship-loadout-${ship.id}'),
                    icon: const Icon(Icons.settings_input_component, size: 18),
                    tooltip: ship.fitted
                        ? tr('Ship & Loadout')
                        : tr(
                            'Loadout not known yet: the journal tells it once '
                            'you board this ship.',
                          ),
                    onPressed: ship.fitted
                        ? () => showDialog<void>(
                            context: context,
                            builder: (_) => _LoadoutDialog(ship.id),
                          )
                        : null,
                  ),
                ),
              ],
            ),
            onTap: ship.system == null || onShowSystem == null || ship.current
                ? null
                : () => onShowSystem!(ship.system!),
          ),
      ],
    );
  }
}

/// How a ship is fitted, or was when the commander flew it last.
class _LoadoutDialog extends StatefulWidget {
  const _LoadoutDialog(this.id);

  final int id;

  @override
  State<_LoadoutDialog> createState() => _LoadoutDialogState();
}

class _LoadoutDialogState extends State<_LoadoutDialog> {
  late final Future<Object?> _loadout = RemoteData.instance.get(
    DataKind.shipLoadout,
    {'ship': widget.id},
  );

  @override
  Widget build(final BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: FutureBuilder(
        future: _loadout,
        builder: (final context, final answer) {
          if (answer.connectionState != ConnectionState.done) {
            return const SizedBox(height: 160, child: EliteSpinner(size: 60));
          }
          final json = answer.data;
          final at = json is Map ? DateTime.tryParse('${json['at']}') : null;
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(12),
            children: [
              if (at != null)
                Text(
                  tr('As of {time}', {'time': formatDateTime(at)}),
                  key: const ValueKey('ship-loadout-at'),
                  style: TextStyle(color: EdnaTheme.label),
                ),
              LoadoutPanel(
                json is Map ? ShipLoadout.tryFromJson(json['ship']) : null,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('Close')),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// What the journal says otherwise than Frontier, whose newer answer is the
/// one shown above it.
Iterable<String> _contradictions(final OwnedShip ship, final DateTime now) => [
  for (final (value, at) in [
    if (ship.contradictedName case final name?)
      ('"$name"', ship.name.journalAt),
    if (ship.contradictedPlace case final place?)
      (
        place.current
            ? tr('Current ship')
            : [?place.station, ?place.system].join(' · '),
        ship.place.journalAt,
      ),
  ])
    tr('Journal, {age}: {value}', {'age': formatAge(at!, now), 'value': value}),
  if (ship.unlistedAt case final at?)
    tr('Not among your ships at Frontier, {age}', {'age': formatAge(at, now)}),
];

/// How long [ship] takes to be brought to the shipyard visited last; `null`
/// if not known, or if it is on its way or elsewhere than the journal says.
String? _transfer(final OwnedShip ship, final DateTime now) {
  final seconds = ship.transferSeconds;
  if (seconds == null ||
      ship.travelling(now) ||
      ship.system?.toLowerCase() != ship.place.journal?.system?.toLowerCase()) {
    return null;
  }
  final m = (seconds / 60).ceil();
  return tr('transfer {time}', {
    'time': m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min',
  });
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
