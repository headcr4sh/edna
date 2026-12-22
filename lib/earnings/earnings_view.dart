import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/l10n/dates.dart';
import 'package:edna/earnings/earnings_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// The credits of this session, or of the last one: what each activity earned, per hour, what was
/// spent, and the latest payments. See `EarningsTracker`. Panels of the pilot
/// dossier, see `PilotDossierView`: it scrolls them.
class EarningsView extends StatelessWidget {
  const EarningsView({
    super.key,
    required this.earnings,
    this.unsoldExploration = 0,
    this.rebuy,
    this.ended = false,
  });

  final EarningsState earnings;

  /// What the exploration data not sold yet is worth, about.
  final int unsoldExploration;

  /// The rebuy of the current ship.
  final int? rebuy;

  /// Whether the session is over: the game is not running.
  final bool ended;

  /// Whether a death would cost more in data than the rebuy itself.
  bool get _dataAtRisk =>
      rebuy != null && rebuy! > 0 && unsoldExploration > rebuy!;

  @override
  Widget build(final BuildContext context) {
    final e = earnings;
    final text = Theme.of(context).textTheme;
    final title = ended ? tr('Last session') : tr('This session');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_dataAtRisk)
          EdnaPanel(
            key: const ValueKey('earnings-risk'),
            children: [
              Row(
                children: [
                  Icon(Icons.warning_amber, color: EdnaTheme.warn),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(
                        'Your unsold exploration data (estimated {data}) is worth '
                        'more than your rebuy ({rebuy}): it is lost if the '
                        'ship is destroyed.',
                        {
                          'data': formatCredits(unsoldExploration),
                          'rebuy': formatCredits(rebuy!),
                        },
                      ),
                      style: TextStyle(color: EdnaTheme.warn),
                    ),
                  ),
                ],
              ),
            ],
          ),
        if (e.isEmpty)
          EdnaPanel(
            title: title,
            children: [
              Text(
                ended
                    ? tr('Nothing earned in the last session.')
                    : tr(
                        'Nothing earned in this session yet. Sell cargo or '
                        'data, redeem vouchers or complete a mission: it '
                        'shows here.',
                      ),
                key: const ValueKey('earnings-empty'),
              ),
            ],
          )
        else ...[
          EdnaPanel(
            key: const ValueKey('earnings-summary'),
            title: title,
            children: [
              Text(
                formatCredits(e.net),
                key: const ValueKey('earnings-net'),
                style: EdnaTheme.numbers(
                  fontSize: text.headlineMedium?.fontSize,
                  color: e.net < 0 ? EdnaTheme.danger : EdnaTheme.orange,
                ),
              ),
              Text(
                tr('Earned {income} · spent {costs}', {
                  'income': formatCredits(e.income),
                  'costs': formatCredits(e.costs),
                }),
              ),
              if (e.span case final span?)
                Text(
                  [
                    formatDuration(span),
                    if (e.perHour(e.net) case final rate?) _perHour(rate),
                  ].join('  ·  '),
                  key: const ValueKey('earnings-rate'),
                  style: text.bodySmall,
                ),
            ],
          ),
          _kinds(
            context,
            tr('Income'),
            const ValueKey('earnings-income'),
            costs: false,
          ),
          _kinds(
            context,
            tr('Expenses'),
            const ValueKey('earnings-costs'),
            costs: true,
          ),
          EdnaPanel(
            key: const ValueKey('earnings-recent'),
            title: tr('Latest payments'),
            collapsible: true,
            children: [for (final p in e.recent) _payment(context, p)],
          ),
        ],
      ],
    );
  }

  String _perHour(final double credits) =>
      tr('{credits}/h', {'credits': formatCredits(credits.round())});

  /// The totals of income or of costs, largest first, with a bar each.
  Widget _kinds(
    final BuildContext context,
    final String title,
    final Key key, {
    required final bool costs,
  }) {
    final rows =
        earnings.totals.entries.where((e) => e.key.cost == costs).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    if (rows.isEmpty) return const SizedBox.shrink();
    final largest = rows
        .map((e) => e.value.abs())
        .reduce((a, b) => a > b ? a : b);
    final small = Theme.of(context).textTheme.bodySmall;
    return EdnaPanel(
      key: key,
      title: title,
      collapsible: true,
      children: [
        for (final row in rows)
          Padding(
            key: ValueKey('earnings-${row.key.name}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(tr(row.key.label))),
                    const SizedBox(width: 8),
                    Text(
                      formatCredits(row.value),
                      style: EdnaTheme.numbers(
                        color: row.value < 0 ? EdnaTheme.danger : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                LinearProgressIndicator(
                  value: largest == 0 ? 0 : row.value.abs() / largest,
                  minHeight: 4,
                  color: costs || row.value < 0
                      ? EdnaTheme.danger
                      : EdnaTheme.orange,
                  backgroundColor: EdnaTheme.panelBorder.withValues(alpha: 0.3),
                ),
                if (!costs)
                  if (earnings.perHour(row.value) case final rate?)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(_perHour(rate), style: small),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _payment(final BuildContext context, final EarningEntry p) {
    final time = formatClock(p.at);
    final amount = p.kind.cost ? -p.amount : p.amount;
    final label = switch (p.kind) {
      EarningKind.purchases => tr('Bought'),
      EarningKind.trade when p.constructionDelivery => tr('Contributed'),
      EarningKind.trade || EarningKind.mining => tr('Sold'),
      _ => tr(p.kind.label),
    };
    final commodities = [
      for (final item in p.commodities)
        '${formatNumber(item.count)} ${tr(commodityNameOf(item.symbol) ?? item.name)}',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(time, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              [
                label,
                ?p.note,
                if (commodities.isNotEmpty) commodities.join(', '),
              ].join(' · '),
              overflow: commodities.isEmpty ? TextOverflow.ellipsis : null,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${amount > 0 ? '+' : ''}${formatCredits(amount)}',
            style: EdnaTheme.numbers(
              color: amount < 0 ? EdnaTheme.danger : EdnaTheme.ok,
            ),
          ),
        ],
      ),
    );
  }
}
