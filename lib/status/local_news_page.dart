import 'package:edna/edcas/edcas.dart';
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/news/local_news.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// Shows the local news in a popup, from the system map: what is going on
/// in the system the player is in, and at the station they are docked at.
/// Told from the journal; the game's own news texts are not in it - but
/// EDCAS's estimate of the next tick, if the player allowed asking it.
Future<void> showLocalNews(final BuildContext context) => showDialog<void>(
  context: context,
  builder: (final context) {
    final session = SessionStorage();
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      key: const ValueKey('local-news-dialog'),
      child: SizedBox(
        width: 560,
        height: size.height * 0.8,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                    child: EdnaHeading(tr('Local News')),
                  ),
                ),
                IconButton(
                  tooltip: tr('Close'),
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: session,
                builder: (final context, _) => LocalNewsView(
                  state: session.localNews,
                  edcasTick: session.edcasEnabled ? fetchEdcasTick : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  },
);

class LocalNewsView extends StatelessWidget {
  const LocalNewsView({super.key, required this.state, this.edcasTick});

  final LocalNewsState state;

  /// Asks EDCAS about the ticks of a system; `null` while it is not to be
  /// asked, see `EdnaAppSettings.edcasFetchData`.
  final Future<EdcasTick?> Function(int systemAddress)? edcasTick;

  static String _state(final String s) => tr(readableState(s));

  Widget _row(final String label, final String? value) => value == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(label)),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: EdnaTheme.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );

  @override
  Widget build(final BuildContext context) {
    final b = state.current;
    if (b == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr('No local news yet. Jump or dock to get some.'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView(
      key: const PageStorageKey('local-news'),
      padding: const EdgeInsets.all(12),
      children: [
        if (b.station != null)
          EdnaPanel(
            key: const ValueKey('local-station'),
            title: b.station!,
            children: [
              _row(tr('Type'), b.stationType),
              _row(tr('Controlled by'), b.stationFaction),
              _row(
                tr('State'),
                b.stationFactionState == null || b.stationFactionState == 'None'
                    ? null
                    : _state(b.stationFactionState!),
              ),
              _row(tr('Economy'), b.stationEconomy),
              _row(tr('Government'), b.stationGovernment),
              if (b.stationServices.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in b.stationServices)
                        Chip(
                          label: Text(_state(s)),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        EdnaPanel(
          key: const ValueKey('local-system'),
          title: b.system,
          children: [
            _row(tr('Controlled by'), b.systemFaction),
            _row(
              tr('State'),
              b.systemFactionState == null || b.systemFactionState == 'None'
                  ? null
                  : _state(b.systemFactionState!),
            ),
            _row(tr('Allegiance'), b.allegiance),
            _row(tr('Government'), b.government),
            _row(
              tr('Economy'),
              [
                b.economy,
                b.secondEconomy,
              ].whereType<String>().where((e) => e != 'None').join(' / '),
            ),
            _row(tr('Security'), b.security),
            _row(
              tr('Population'),
              b.population == null ? null : formatNumber(b.population!),
            ),
            _row(tr('Power'), b.power),
            _row(
              tr('Power state'),
              b.powerState == null ? null : _state(b.powerState!),
            ),
          ],
        ),
        if ((edcasTick, b.systemAddress) case (final ask?, final address?))
          _EdcasTickPanel(
            key: ValueKey('edcas-$address'),
            systemAddress: address,
            ask: ask,
          ),
        if (b.conflicts.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('local-conflicts'),
            title: tr('Conflicts'),
            children: [
              for (final c in b.conflicts)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    tr(
                      '{type} ({status}): {a} against {b}, {wa}:{wb} days won',
                      {
                        'type': _state(c.type),
                        'status': _state(c.status),
                        'a': c.faction1,
                        'b': c.faction2,
                        'wa': c.won1 ?? 0,
                        'wb': c.won2 ?? 0,
                      },
                    ),
                  ),
                ),
            ],
          ),
        if (b.factions.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('local-factions'),
            title: tr('Factions'),
            children: [for (final f in b.factions) _FactionRow(f)],
          ),
        if (state.history.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('local-history'),
            title: tr('Earlier stops'),
            children: [
              for (final h in state.history)
                ListTile(
                  dense: true,
                  title: Text(
                    h.station == null ? h.system : '${h.station}, ${h.system}',
                  ),
                  subtitle: Text(
                    [
                      ?h.systemFaction,
                      if (h.systemFactionState != null &&
                          h.systemFactionState != 'None')
                        _state(h.systemFactionState!),
                      if (h.conflicts.isNotEmpty)
                        tr('{n} conflicts', {'n': h.conflicts.length}),
                    ].join(' · '),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _FactionRow extends StatelessWidget {
  const _FactionRow(this.faction);

  final LocalFaction faction;

  @override
  Widget build(final BuildContext context) {
    final f = faction;
    final states = [
      for (final s in f.active)
        tr('{state} (active)', {'state': tr(readableState(s))}),
      for (final s in f.pending)
        tr('{state} (pending)', {'state': tr(readableState(s))}),
      for (final s in f.recovering)
        tr('{state} (recovering)', {'state': tr(readableState(s))}),
    ];
    return Padding(
      key: ValueKey('faction-${f.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(f.name)),
              if (f.influence != null)
                Text('${(f.influence! * 100).toStringAsFixed(1)} %'),
            ],
          ),
          if (f.influence != null)
            LinearProgressIndicator(
              value: f.influence!.clamp(0.0, 1.0),
              color: EdnaTheme.orange,
            ),
          if (states.isNotEmpty)
            Text(
              states.join(', '),
              style: const TextStyle(fontSize: EdnaTheme.fontSmall),
            ),
        ],
      ),
    );
  }
}

/// When the system ticked last and is expected to tick next, as EDCAS
/// tells; nothing while EDCAS knows too little.
class _EdcasTickPanel extends StatefulWidget {
  const _EdcasTickPanel({
    super.key,
    required this.systemAddress,
    required this.ask,
  });

  final int systemAddress;
  final Future<EdcasTick?> Function(int systemAddress) ask;

  @override
  State<_EdcasTickPanel> createState() => _EdcasTickPanelState();
}

class _EdcasTickPanelState extends State<_EdcasTickPanel> {
  late final Future<EdcasTick?> _answer = widget.ask(widget.systemAddress);

  @override
  Widget build(final BuildContext context) => FutureBuilder<EdcasTick?>(
    future: _answer,
    builder: (final context, final snapshot) {
      final t = snapshot.data;
      final small = Theme.of(context).textTheme.bodySmall;
      if (snapshot.hasError) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(
            tr('EDCAS could not be asked about this system.'),
            key: const ValueKey('edcas-error'),
            style: small,
          ),
        );
      }
      if (t == null) return const SizedBox.shrink();
      return EdnaPanel(
        key: const ValueKey('edcas-tick'),
        title: tr('BGS tick (EDCAS)'),
        children: [
          if (t.lastTick case final last?)
            _line(
              tr('Last tick'),
              tr('by {time}', {'time': formatDateTime(last)}),
            ),
          _line(
            tr('Next tick'),
            tr('around {time}, ± {minutes} min', {
              'time': formatDateTime(t.nextTick),
              'minutes': t.windowMinutes,
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              tr(
                'An estimate by EDCAS, from the {n} ticks it detected in the '
                'influence readings commanders sent it.',
                {'n': t.samples},
              ),
              key: const ValueKey('edcas-estimate'),
              style: small,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: const ValueKey('edcas-open'),
              onPressed: () => openLink(t.url),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(tr('Open in EDCAS')),
            ),
          ),
        ],
      );
    },
  );

  Widget _line(final String label, final String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          value,
          style: TextStyle(
            color: EdnaTheme.orange,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}
