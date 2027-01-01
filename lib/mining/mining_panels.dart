import 'dart:async';

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/l10n/dates.dart' show formatDate;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/mining/edtools_res.dart';
import 'package:edna/mining/mining_tracker.dart';
import 'package:edna/mining/res_sightings.dart' show ResSighting, withSightings;
import 'package:edna/system_map/overlay_list.dart';
import 'package:edna/system_map/system_name_row.dart';
import 'package:edna/system_map/toolbar_filters.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/hud_filter_panel.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

/// What the system map shows while the activity is mining, see
/// `ActivityPanels`: the last prospector result, what was refined this
/// session (see `MiningTracker`), and the RES nearest to the player, from
/// edtools.cc.

/// Shown before anything was mined.
class NothingMined extends StatelessWidget {
  const NothingMined({super.key});

  @override
  Widget build(final BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 380),
    child: Text(
      tr(
        'Nothing mined in this session yet. Launch a prospector '
        'limpet: its result shows here.',
      ),
      style: TextStyle(color: EdnaTheme.label),
    ),
  );
}

/// The last prospector result in large type, with the materials this device
/// highlights.
class ProspectorList extends StatelessWidget {
  const ProspectorList({
    super.key,
    required this.prospect,
    this.highlights = const {},
    this.onToggleHighlight,
  });

  final Prospect prospect;
  final Set<String> highlights;
  final void Function(String material)? onToggleHighlight;

  @override
  Widget build(final BuildContext context) {
    final p = prospect;
    final content = switch (p.content) {
      AsteroidContent.high => (tr('High'), EdnaTheme.ok),
      AsteroidContent.medium => (tr('Medium'), EdnaTheme.warn),
      AsteroidContent.low => (tr('Low'), EdnaTheme.label),
      null => null,
    };
    final hit = p.materials.any((final m) => highlights.contains(m.name));
    return OverlayList(
      key: const ValueKey('mining-prospect'),
      title: tr('Last prospector'),
      trailing: p.remaining == null
          ? ''
          : tr('{n} % left', {'n': p.remaining!.toStringAsFixed(0)}),
      systemKey: ValueKey(p.at),
      rows: [
        if (content != null)
          Text(
            tr('Content: {level}', {'level': content.$1}),
            key: const ValueKey('mining-content'),
            style: TextStyle(color: content.$2),
          ),
        if (p.motherlode case final core?)
          Row(
            key: const ValueKey('mining-motherlode'),
            spacing: 8,
            children: [
              Icon(Icons.diamond, color: EdnaTheme.ok),
              Text(
                tr('Motherlode: {material}', {'material': core}),
                softWrap: false,
                style: TextStyle(
                  fontSize: EdnaTheme.fontTitle,
                  fontWeight: FontWeight.bold,
                  color: EdnaTheme.ok,
                ),
              ),
            ],
          )
        else if (p.materials.isEmpty)
          Text(
            tr('Nothing worth mining.'),
            key: const ValueKey('mining-nothing'),
            style: TextStyle(color: EdnaTheme.label),
          ),
        for (final m in p.materials)
          _material(m.name, m.percent, highlights.contains(m.name)),
        if (highlights.isNotEmpty && !hit && p.materials.isNotEmpty)
          Text(
            tr('None of your highlighted materials.'),
            key: const ValueKey('mining-no-hit'),
            style: TextStyle(color: EdnaTheme.label),
          ),
      ],
    );
  }

  Widget _material(
    final String name,
    final double percent,
    final bool highlighted,
  ) {
    final style = TextStyle(
      fontSize: EdnaTheme.fontTitle,
      color: highlighted ? EdnaTheme.ok : null,
    );
    return Row(
      key: ValueKey('mining-material-$name'),
      children: [
        IconButton(
          tooltip: tr('Highlight this material'),
          visualDensity: VisualDensity.compact,
          icon: Icon(
            highlighted ? Icons.star : Icons.star_border,
            color: highlighted ? EdnaTheme.ok : null,
          ),
          onPressed: onToggleHighlight == null
              ? null
              : () => onToggleHighlight!(name),
        ),
        Expanded(
          child: Text(
            name,
            softWrap: false,
            style: highlighted
                ? style.copyWith(fontWeight: FontWeight.bold)
                : style,
          ),
        ),
        const SizedBox(width: 16),
        Text('${percent.toStringAsFixed(1)} %', style: style),
      ],
    );
  }
}

Widget _line(final String label, final String value, {final String? id}) => Row(
  key: ValueKey(id ?? label),
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  spacing: 16,
  children: [
    Text(label, softWrap: false, style: TextStyle(color: EdnaTheme.label)),
    Text(value, softWrap: false),
  ],
);

/// What was refined and used this session.
class RefinedList extends StatelessWidget {
  const RefinedList({super.key, required this.mining});

  final MiningSession mining;

  @override
  Widget build(final BuildContext context) {
    final m = mining;
    final sorted = m.refined.entries.toList()
      ..sort((final a, final b) => b.value.compareTo(a.value));
    return OverlayList(
      key: const ValueKey('mining-refined'),
      title: tr('Refined this session'),
      trailing: '${formatNumber(m.totalRefined)} t',
      systemKey: const ValueKey('mining-refined-rows'),
      rows: [
        for (final e in sorted)
          _line(e.key, '${formatNumber(e.value)} t', id: 'refined-${e.key}'),
        if (m.tonsPerHour case final rate?)
          _line(
            tr('Tons per hour'),
            rate.toStringAsFixed(1),
            id: 'mining-rate',
          ),
        if (m.site case final site?)
          _line(tr('Site'), site.label, id: 'mining-site'),
        if (m.started case final started?)
          _Since(key: const ValueKey('mining-since'), started: started),
        _line(tr('Prospector limpets'), formatNumber(m.prospectors)),
        _line(tr('Collector limpets'), formatNumber(m.collectors)),
        _line(tr('Asteroids prospected'), formatNumber(m.prospected)),
        if (m.cracked > 0) _line(tr('Cores cracked'), formatNumber(m.cracked)),
      ],
    );
  }
}

/// How long the player has been mining, ticking along.
class _Since extends StatefulWidget {
  const _Since({super.key, required this.started});

  final DateTime started;

  @override
  State<_Since> createState() => _SinceState();
}

class _SinceState extends State<_Since> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final span = DateTime.now().difference(widget.started);
    return _line(
      tr('Mining for'),
      formatDuration(span.isNegative ? Duration.zero : span),
    );
  }
}

/// The kinds of RES listed. Kept here and not in the list, which is built
/// anew for every system the map shows.
final ValueNotifier<Set<ResKind>> _kinds = ValueNotifier({...ResKind.values});

/// Chooses the kinds of RES [ResNearbyList] lists.
class ResFilterButton extends StatelessWidget {
  const ResFilterButton({super.key});

  @override
  Widget build(final BuildContext context) => ToolbarFilters(
    key: const ValueKey('mining-filters'),
    listenable: _kinds,
    filters: () => [
      HudFilterSection(tr('Resource Extraction Sites nearby')),
      for (final kind in ResKind.values)
        HudFilterToggle(
          key: ValueKey('mining-kind-${kind.name}'),
          label: kind.label,
          value: _kinds.value.contains(kind),
          onChanged: (final on) => _kinds.value = on
              ? {..._kinds.value, kind}
              : ({..._kinds.value}..remove(kind)),
        ),
    ],
  );
}

/// The RES nearest to the player, from the list CMDR VicTic keeps at
/// edtools.cc: where in each system they are, and what is there besides.
class ResNearbyList extends StatefulWidget {
  const ResNearbyList({
    super.key,
    required this.here,
    this.ask = loadResList,
    this.sightings = const [],
  });

  /// The system the player is in, `null` while unknown.
  final GalaxySystem? here;

  /// Reads the RES systems of edtools.cc.
  final Future<ResList> Function() ask;

  /// The RES the journal told of: they go before the list's.
  final List<ResSighting> sightings;

  @visibleForTesting
  static ValueListenable<Set<ResKind>> get kinds => _kinds;

  @override
  State<ResNearbyList> createState() => _ResNearbyListState();
}

class _ResNearbyListState extends State<ResNearbyList> {
  late final Future<ResList> _list = widget.ask();

  @override
  Widget build(final BuildContext context) => FutureBuilder<ResList>(
    future: _list,
    builder: (final context, final snap) => ValueListenableBuilder(
      valueListenable: _kinds,
      builder: (final context, final kinds, _) {
        final here = widget.here;
        // What the journal told goes before the list, even without it.
        final near = here == null
            ? const <(ResSystem, double)>[]
            : withSightings(
                snap.data ?? const ResList(),
                widget.sightings,
              ).nearest(here, kinds: kinds);
        return OverlayList(
          key: const ValueKey('mining-res'),
          title: tr('Resource Extraction Sites nearby'),
          trailing: formatNumber(near.length),
          systemKey: const ValueKey('mining-res-rows'),
          rows: [
            if (here == null)
              Text(
                tr('Your position is not known yet.'),
                key: const ValueKey('mining-res-nowhere'),
                style: TextStyle(color: EdnaTheme.label),
              ),
            for (final (system, ly) in near)
              _ResSystemRow(
                key: ValueKey('mining-res-${system.name}'),
                system: system,
                ly: ly,
                kinds: kinds,
              ),
            Padding(
              key: const ValueKey('mining-res-source'),
              padding: const EdgeInsets.only(top: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  tr(
                    'From the RES Distances Calculator of CMDR VicTic at '
                    'edtools.cc, entered by hand and not complete; list as of '
                    '{date}.',
                    {'date': formatDate(edtoolsResDate)},
                  ),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: EdnaTheme.label),
                ),
              ),
            ),
            Align(
              key: const ValueKey('mining-res-open'),
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: Text(tr('Open the RES Distances Calculator')),
                onPressed: () => openLink(Uri.parse(edtoolsResPage)),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// One system of the RES list: its distance, its RES and the author's notes.
class _ResSystemRow extends StatelessWidget {
  const _ResSystemRow({
    super.key,
    required this.system,
    required this.ly,
    required this.kinds,
  });

  final ResSystem system;
  final double ly;
  final Set<ResKind> kinds;

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SystemNameRow(
          name: system.name,
          title:
              '${system.name}  ·  ${ly < 0.01 ? tr('This system') : tr('{ly} ly away', {'ly': ly.toStringAsFixed(1)})}',
        ),
        if (system.fromJournal)
          Text(
            tr('As your journal tells'),
            key: ValueKey('mining-res-journal-${system.name}'),
            style: text.bodySmall?.copyWith(color: EdnaTheme.ok),
          ),
        for (final MapEntry(key: kind, value: bodies) in system.sites.entries)
          if (kinds.contains(kind))
            Text(
              [
                kind.label,
                if (bodies.isNotEmpty)
                  [
                    for (final (body, ls) in bodies)
                      ls == null ? body : '$body (${formatNumber(ls)} ls)',
                  ].join(', '),
              ].join(': '),
              softWrap: false,
              style: text.bodySmall,
            ),
        if (system.notes case final notes?)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              notes,
              style: text.bodySmall?.copyWith(color: EdnaTheme.label),
            ),
          ),
      ],
    );
  }
}
