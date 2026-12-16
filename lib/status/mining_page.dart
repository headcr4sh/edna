import 'dart:async';

import 'package:edna/app_settings.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/mining/mining_tracker.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// The mining assistant: the last prospector result in large type, with the
/// materials this device highlights, and what was refined this session. See
/// `MiningTracker`.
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
  });

  final MiningSession mining;
  final Set<String> highlights;
  final void Function(String material)? onToggleHighlight;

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
