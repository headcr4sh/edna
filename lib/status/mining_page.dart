import 'dart:async';

import 'package:edna/app_settings.dart';
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/l10n/dates.dart' show formatDate;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/mining/edtools_res.dart';
import 'package:edna/mining/mining_tracker.dart';
import 'package:edna/mining/res_sightings.dart' show ResSighting, withSightings;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// The mining assistant: the last prospector result in large type, with the
/// materials this device highlights, what was refined this session (see
/// `MiningTracker`), and the RES nearest to the player, from edtools.cc.
class MiningPage extends StatelessWidget {
  const MiningPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    final settings = EdnaAppSettings();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, settings]),
        builder: (final context, _) => MiningView(
          mining: session.mining,
          highlights: settings.miningHighlights,
          here: session.currentGalaxySystem,
          resList: loadResList,
          resSightings: session.resSightings,
          onToggleHighlight: (final material) {
            final set = {...settings.miningHighlights};
            if (!set.remove(material)) set.add(material);
            settings.miningHighlights = set;
          },
        ),
      ),
    );
  }
}

class MiningView extends StatelessWidget {
  const MiningView({
    super.key,
    required this.mining,
    this.highlights = const {},
    this.onToggleHighlight,
    this.here,
    this.resList,
    this.resSightings = const [],
  });

  final MiningSession mining;
  final Set<String> highlights;
  final void Function(String material)? onToggleHighlight;

  /// The system the player is in, `null` while unknown.
  final GalaxySystem? here;

  /// Reads the RES systems of edtools.cc; no RES panel without.
  final Future<ResList> Function()? resList;

  /// The RES the journal told of: they go before the list's.
  final List<ResSighting> resSightings;

  @override
  Widget build(final BuildContext context) {
    final m = mining;
    return ListView(
      key: const PageStorageKey('mining'),
      padding: const EdgeInsets.all(12),
      children: [
        if (m.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              tr(
                'Nothing mined in this session yet. Launch a prospector '
                'limpet: its result shows here.',
              ),
              style: TextStyle(color: EdnaTheme.label),
            ),
          ),
        if (m.lastProspect case final p?)
          _ProspectPanel(
            prospect: p,
            highlights: highlights,
            onToggleHighlight: onToggleHighlight,
          ),
        _RefinedPanel(mining: m),
        if (resList case final ask?)
          _ResPanel(here: here, ask: ask, sightings: resSightings),
      ],
    );
  }
}

class _ProspectPanel extends StatelessWidget {
  const _ProspectPanel({
    required this.prospect,
    required this.highlights,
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
    final hit = p.materials.any((m) => highlights.contains(m.name));
    return EdnaPanel(
      key: const ValueKey('mining-prospect'),
      title: tr('Last prospector'),
      children: [
        if (content != null || p.remaining != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              [
                if (content != null)
                  tr('Content: {level}', {'level': content.$1}),
                if (p.remaining != null)
                  tr('{n} % left', {'n': p.remaining!.toStringAsFixed(0)}),
              ].join(' · '),
              key: const ValueKey('mining-content'),
              style: TextStyle(color: content?.$2 ?? EdnaTheme.label),
            ),
          ),
        if (p.motherlode != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              key: const ValueKey('mining-motherlode'),
              children: [
                Icon(Icons.diamond, color: EdnaTheme.ok),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Motherlode: {material}', {'material': p.motherlode!}),
                    style: TextStyle(
                      fontSize: EdnaTheme.fontTitle,
                      fontWeight: FontWeight.bold,
                      color: EdnaTheme.ok,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (p.materials.isEmpty && p.motherlode == null)
          Text(
            tr('Nothing worth mining.'),
            style: TextStyle(color: EdnaTheme.label),
          ),
        for (final m in p.materials)
          Row(
            key: ValueKey('mining-material-${m.name}'),
            children: [
              IconButton(
                tooltip: tr('Highlight this material'),
                icon: Icon(
                  highlights.contains(m.name) ? Icons.star : Icons.star_border,
                  color: highlights.contains(m.name) ? EdnaTheme.ok : null,
                ),
                onPressed: onToggleHighlight == null
                    ? null
                    : () => onToggleHighlight!(m.name),
              ),
              Expanded(
                child: Text(
                  m.name,
                  style: TextStyle(
                    fontSize: EdnaTheme.fontTitle,
                    fontWeight: highlights.contains(m.name)
                        ? FontWeight.bold
                        : null,
                    color: highlights.contains(m.name) ? EdnaTheme.ok : null,
                  ),
                ),
              ),
              Text(
                '${m.percent.toStringAsFixed(1)} %',
                style: TextStyle(
                  fontSize: EdnaTheme.fontTitle,
                  color: highlights.contains(m.name) ? EdnaTheme.ok : null,
                ),
              ),
            ],
          ),
        if (highlights.isNotEmpty && !hit && p.materials.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('None of your highlighted materials.'),
              key: const ValueKey('mining-no-hit'),
              style: TextStyle(color: EdnaTheme.label),
            ),
          ),
      ],
    );
  }
}

class _RefinedPanel extends StatelessWidget {
  const _RefinedPanel({required this.mining});

  final MiningSession mining;

  @override
  Widget build(final BuildContext context) {
    final m = mining;
    final sorted = m.refined.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final rate = m.tonsPerHour;
    Widget line(final String label, final String value, {final Key? key}) =>
        Padding(
          key: key,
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
      key: const ValueKey('mining-refined'),
      title: tr('Refined this session'),
      trailing: Text(
        '${formatNumber(m.totalRefined)} t',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      children: [
        for (final e in sorted) line(e.key, '${formatNumber(e.value)} t'),
        if (sorted.isNotEmpty) EdnaTheme.blockGap,
        if (rate != null)
          line(
            tr('Tons per hour'),
            rate.toStringAsFixed(1),
            key: const ValueKey('mining-rate'),
          ),
        if (m.site case final site?)
          line(
            tr('Site'),
            _resKindName(site),
            key: const ValueKey('mining-site'),
          ),
        if (m.started != null) _Since(started: m.started!),
        line(tr('Prospector limpets'), formatNumber(m.prospectors)),
        line(tr('Collector limpets'), formatNumber(m.collectors)),
        line(tr('Asteroids prospected'), formatNumber(m.prospected)),
        if (m.cracked > 0) line(tr('Cores cracked'), formatNumber(m.cracked)),
      ],
    );
  }
}

/// How long the player has been mining, ticking along.
class _Since extends StatefulWidget {
  const _Since({required this.started});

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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr('Mining for'),
              style: TextStyle(color: EdnaTheme.label),
            ),
          ),
          Text(formatDuration(span.isNegative ? Duration.zero : span)),
        ],
      ),
    );
  }
}

/// The RES nearest to the player, from the list CMDR VicTic keeps at
/// edtools.cc: where in each system they are, and what is there besides.
class _ResPanel extends StatefulWidget {
  const _ResPanel({
    required this.here,
    required this.ask,
    required this.sightings,
  });

  final GalaxySystem? here;
  final Future<ResList> Function() ask;
  final List<ResSighting> sightings;

  @override
  State<_ResPanel> createState() => _ResPanelState();
}

class _ResPanelState extends State<_ResPanel> {
  late final Future<ResList> _list = widget.ask();
  final Set<ResKind> _kinds = {...ResKind.values};

  @override
  Widget build(final BuildContext context) => EdnaPanel(
    key: const ValueKey('mining-res'),
    title: tr('Resource Extraction Sites nearby'),
    collapsible: true,
    children: [
      FutureBuilder<ResList>(
        future: _list,
        builder: (final context, final snap) {
          if (!snap.hasError && !snap.hasData) {
            return const LinearProgressIndicator();
          }
          // What the journal told goes before the list.
          final list = withSightings(
            snap.data ?? const ResList(),
            widget.sightings,
          );
          final here = widget.here;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final kind in ResKind.values)
                    FilterChip(
                      label: Text(_resKindName(kind)),
                      selected: _kinds.contains(kind),
                      onSelected: (final on) => setState(
                        () => on ? _kinds.add(kind) : _kinds.remove(kind),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (here == null)
                Text(
                  tr('Your position is not known yet.'),
                  style: TextStyle(color: EdnaTheme.label),
                )
              else
                for (final (system, ly) in list.nearest(here, kinds: _kinds))
                  _ResSystemTile(system: system, ly: ly, kinds: _kinds),
              const SizedBox(height: 8),
              Text(
                tr(
                  'From the RES Distances Calculator of CMDR VicTic at '
                  'edtools.cc, entered by hand and not complete; list as of '
                  '{date}.',
                  {'date': formatDate(edtoolsResDate)},
                ),
                key: const ValueKey('mining-res-source'),
                style: TextStyle(color: EdnaTheme.label),
              ),
              TextButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: Text(tr('Open the RES Distances Calculator')),
                onPressed: () => openLink(Uri.parse(edtoolsResPage)),
              ),
            ],
          );
        },
      ),
    ],
  );
}

/// One system of the RES list: its distance, its RES and the author's notes.
class _ResSystemTile extends StatelessWidget {
  const _ResSystemTile({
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
      key: ValueKey('mining-res-${system.name}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${system.name}  ·  ${ly < 0.01 ? tr('This system') : tr('{ly} ly away', {'ly': ly.toStringAsFixed(1)})}',
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.copy, size: 18),
              tooltip: tr('Copy the system name'),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: system.name)),
            ),
          ],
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
                _resKindName(kind),
                if (bodies.isNotEmpty)
                  [
                    for (final (body, ls) in bodies)
                      ls == null ? body : '$body (${formatNumber(ls)} ls)',
                  ].join(', '),
              ].join(': '),
              style: text.bodySmall,
            ),
        if (system.notes case final notes?)
          Text(notes, style: text.bodySmall?.copyWith(color: EdnaTheme.label)),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// The name of a kind of RES, as the bounty hunting page has it.
String _resKindName(final ResKind kind) => switch (kind) {
  ResKind.hazardous => tr('Hazardous RES'),
  ResKind.high => tr('High RES'),
  ResKind.medium => tr('Medium RES'),
  ResKind.low => tr('Low RES'),
};
