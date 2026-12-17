import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Survey progress, identified organisms and habitat matches for one body.
class BioSignalDetails extends StatelessWidget {
  const BioSignalDetails({
    super.key,
    required this.body,
    this.inlineStatus = false,
  });

  final SurveyBody body;

  /// Shows the Codex and sampling status as text inside a body card.
  final bool inlineStatus;

  @override
  Widget build(final BuildContext context) {
    final b = body;
    final small = Theme.of(context).textTheme.bodySmall;
    final candidates = b.possibleSpecies
      ..sort((a, b) {
        final byValue = b.value.compareTo(a.value);
        return byValue != 0 ? byValue : a.name.compareTo(b.name);
      });
    final knownGenera = {
      for (final g in b.genuses) g.species?.genus ?? bioSymbol(g.id),
    };
    // A Codex entry identifies a variant but does not collect a sample.
    int samplingOrder(SurveyGenus g) => g.done
        ? 2
        : g.samples > 0
        ? 0
        : 1;
    final signals =
        [
          for (final (index, g) in b.genuses.indexed)
            (
              index: index,
              organism: g,
              payout: bioSignalPayout(g, candidates),
              candidates: [
                if (g.symbol == null)
                  for (final candidate in candidates)
                    if (candidate.genus == bioSymbol(g.id)) candidate,
              ],
            ),
        ]..sort((a, b) {
          final byProgress = samplingOrder(
            a.organism,
          ).compareTo(samplingOrder(b.organism));
          if (byProgress != 0) return byProgress;
          final byValue = (b.payout?.high ?? -1).compareTo(
            a.payout?.high ?? -1,
          );
          return byValue != 0 ? byValue : a.index.compareTo(b.index);
        });
    final unassigned = candidates.where((c) => !knownGenera.contains(c.genus));
    // Known genera show missing predictions in their own rows. Each
    // remaining candidate genus can account for one unnamed signal.
    final missing =
        b.bio - signals.length - unassigned.map((c) => c.genus).toSet().length;
    // The target row already dims the entire body once it is complete.
    final dimCompletedSignals = !inlineStatus && !b.bioDone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (inlineStatus)
          Wrap(
            spacing: 12,
            children: [
              Text(
                tr('{done} of {total} analysed', {
                  'done': b.analysed,
                  'total': b.bio,
                }),
                style: TextStyle(
                  color: b.analysed >= b.bio ? EdnaTheme.ok : EdnaTheme.orange,
                  fontSize: EdnaTheme.fontSmall,
                ),
              ),
              Text(
                tr('{done} of {total} logged in Codex', {
                  'done': b.codexScanned,
                  'total': b.bio,
                }),
                style: TextStyle(
                  color: b.codexScanned >= b.bio
                      ? EdnaTheme.ok
                      : EdnaTheme.orange,
                  fontSize: EdnaTheme.fontSmall,
                ),
              ),
            ],
          ),
        if (inlineStatus && b.mapped && b.genuses.isEmpty)
          Text(tr('Genera not known yet.'), style: small),
        for (final (:organism, :candidates, :payout, index: _) in signals)
          Opacity(
            key: ValueKey(
              'survey-genus-${b.id}-${organism.id}${organism.symbol ?? ''}',
            ),
            opacity:
                dimCompletedSignals && organism.done && organism.codexScanned
                ? .55
                : 1,
            child: _BioSignal(
              organism: organism,
              candidates: candidates,
              payout: payout,
              inlineStatus: inlineStatus,
            ),
          ),
        if (unassigned.isNotEmpty) ...[
          const SizedBox(height: 4),
          _PossibleSpecies(candidates: unassigned),
        ],
        if (missing > 0)
          Text(
            missing == 1
                ? tr('1 signal could not be predicted')
                : tr('{count} signals could not be predicted', {
                    'count': missing,
                  }),
            style: small?.copyWith(color: EdnaTheme.warn),
          ),
      ],
    );
  }
}

class _PossibleSpecies extends StatelessWidget {
  const _PossibleSpecies({required this.candidates});

  final Iterable<BioSpecies> candidates;

  @override
  Widget build(final BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Possible species'),
          style: small?.copyWith(fontWeight: FontWeight.bold),
        ),
        for (final s in candidates)
          Text('${s.name} · ${formatCredits(s.value)}', style: small),
      ],
    );
  }
}

class _BioSignal extends StatelessWidget {
  const _BioSignal({
    required this.organism,
    required this.candidates,
    required this.payout,
    required this.inlineStatus,
  });

  final SurveyGenus organism;
  final List<BioSpecies> candidates;
  final PayoutRange? payout;
  final bool inlineStatus;

  String? get _payoutText {
    if (organism.species case final species?) {
      return formatCredits(species.value);
    }
    final range = payout;
    if (range == null || candidates.length == 1) return null;
    final (low: low, high: high) = range;
    return low == high
        ? tr('≈ {credits}', {'credits': formatCredits(low)})
        : '${formatNumber(low)}–${formatCredits(high)}';
  }

  @override
  Widget build(final BuildContext context) {
    final g = organism;
    final color = g.done ? EdnaTheme.ok : EdnaTheme.orange;
    final codex = g.codexScanned ? tr('Codex logged') : tr('Codex pending');
    final samples = tr('{count}/3 samples', {'count': g.samples});
    final small = Theme.of(context).textTheme.bodySmall;
    final payout = _payoutText;
    final unknown =
        g.symbol == null && g.identifiedName == null && candidates.isEmpty;
    const speciesIndent = EdgeInsets.only(left: 8);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.identifiedName ?? g.species?.name ?? g.name),
                if (unknown)
                  Padding(
                    padding: speciesIndent,
                    child: Wrap(
                      spacing: 8,
                      children: [
                        Text(
                          tr('Unknown species'),
                          style: small?.copyWith(color: EdnaTheme.warn),
                        ),
                        if (payout != null) Text(payout, style: small),
                      ],
                    ),
                  )
                else if (payout != null)
                  Padding(
                    padding: g.species == null
                        ? EdgeInsets.zero
                        : speciesIndent,
                    child: Text(payout, style: small),
                  ),
                if (candidates.isNotEmpty)
                  Padding(
                    padding: speciesIndent,
                    child: _PossibleSpecies(candidates: candidates),
                  ),
                if (inlineStatus)
                  Wrap(
                    spacing: 8,
                    children: [
                      Text(
                        codex,
                        style: small?.copyWith(
                          color: g.codexScanned
                              ? EdnaTheme.ok
                              : EdnaTheme.label,
                        ),
                      ),
                      Text(samples, style: small?.copyWith(color: color)),
                    ],
                  ),
              ],
            ),
          ),
          if (!inlineStatus)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: codex,
                  child: Icon(
                    g.codexScanned ? Icons.menu_book : Icons.menu_book_outlined,
                    size: 16,
                    color: g.codexScanned ? EdnaTheme.ok : EdnaTheme.label,
                  ),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: samples,
                  child: Row(
                    children: [
                      for (var i = 1; i <= 3; i++)
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(left: 4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: g.samples >= i ? color : Colors.transparent,
                            border: EdnaTheme.frame(color: color),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
