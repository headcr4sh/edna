import 'dart:math' as math;

import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/l10n/dates.dart';
import 'package:edna/earnings/earnings_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/counted_since.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

/// The credits of this session, or of the last one: what it was spent on,
/// what each activity earned, per hour, and the latest payments. See `EarningsTracker`. Panels of the pilot
/// dossier, see `PilotDossierView`: it scrolls them.
class EarningsView extends StatelessWidget {
  const EarningsView({
    super.key,
    required this.earnings,
    this.unsoldExploration = 0,
    this.unsoldSince,
    this.rebuy,
    this.ended = false,
  });

  final EarningsState earnings;

  /// What the exploration data not sold yet is worth, about.
  final int unsoldExploration;

  /// Since when it counts, if older journals are missing.
  final DateTime? unsoldSince;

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
              ?countedSince(unsoldSince),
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
            children: [_summary(context)],
          ),
          _income(context),
          EdnaPanel(
            key: const ValueKey('earnings-recent'),
            title: tr('Latest payments'),
            collapsible: true,
            children: [for (final p in e.recent) EarningPayment(p)],
          ),
        ],
      ],
    );
  }

  String _perHour(final double credits) =>
      tr('{credits}/h', {'credits': formatCredits(credits.round())});

  /// What is left, earned and spent - and what it was spent on beside it, or
  /// below on narrow screens.
  Widget _summary(final BuildContext context) {
    final e = earnings;
    final text = Theme.of(context).textTheme;
    final sums = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
    );
    if (e.costs <= 0) return sums;
    return LayoutBuilder(
      builder: (final context, final constraints) => constraints.maxWidth >= 600
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: sums),
                const SizedBox(width: 24),
                Expanded(child: _Expenses(earnings: e, size: 96)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sums,
                const SizedBox(height: 14),
                _Expenses(earnings: e, size: 64),
              ],
            ),
    );
  }

  /// What was earned, largest first, with a bar each.
  Widget _income(final BuildContext context) {
    final rows = earnings.totals.entries.where((e) => !e.key.cost).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (rows.isEmpty) return const SizedBox.shrink();
    final largest = rows
        .map((e) => e.value.abs())
        .reduce((a, b) => a > b ? a : b);
    final small = Theme.of(context).textTheme.bodySmall;
    return EdnaPanel(
      key: const ValueKey('earnings-income'),
      title: tr('Income'),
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
                  color: row.value < 0 ? EdnaTheme.danger : EdnaTheme.orange,
                  backgroundColor: EdnaTheme.panelBorder.withValues(alpha: 0.3),
                ),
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
}

/// A payment: when, what for and how much.
class EarningPayment extends StatelessWidget {
  const EarningPayment(this.payment, {super.key});

  final EarningEntry payment;

  @override
  Widget build(final BuildContext context) {
    final p = payment;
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    label,
                    ?p.note,
                    if (commodities.isNotEmpty) commodities.join(', '),
                  ].join(' · '),
                  overflow: commodities.isEmpty ? TextOverflow.ellipsis : null,
                ),
                if (p.system != null)
                  Text(
                    [?p.station, p.system].join(' · '),
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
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

/// What the credits of the session were spent on: a pie, and beside it what
/// each slice is.
class _Expenses extends StatelessWidget {
  const _Expenses({required this.earnings, required this.size});

  final EarningsState earnings;

  /// The width of the pie.
  final double size;

  /// One colour for each kind of cost, always the same. Any two can be told
  /// apart side by side, also with a red-green colour blindness: check that
  /// when changing one. The HUD does not recolour them for that reason.
  static const _colors = {
    EarningKind.purchases: Color(0xFF38D8C8),
    EarningKind.repairs: Color(0xFF06A1EF),
    EarningKind.fuel: Color(0xFF4CB319),
    EarningKind.supplies: Color(0xFF8F3BE3),
    EarningKind.rebuy: Color(0xFF9E412E),
    EarningKind.fines: Color(0xFFFA4CA3),
  };

  @override
  Widget build(final BuildContext context) {
    final slices = [
      for (final MapEntry(key: kind, value: color) in _colors.entries)
        if (earnings.totals[kind] case final amount? when amount > 0)
          (kind: kind, color: color, amount: amount),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    final sum = slices.fold(0, (final a, final s) => a + s.amount);
    String share(final int amount) {
      final percent = amount * 100 / sum;
      return percent < 1 ? '<1%' : '${percent.round()}%';
    }

    return Column(
      key: const ValueKey('earnings-costs'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Expenses').toUpperCase(), style: EdnaTheme.subHeading),
        const SizedBox(height: 8),
        Row(
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _PiePainter([
                for (final s in slices) (s.color, s.amount / sum),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                children: [
                  for (final s in slices)
                    Padding(
                      key: ValueKey('earnings-${s.kind.name}'),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox.square(
                            dimension: 10,
                            child: ColoredBox(color: s.color),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr(s.kind.label),
                              style: const TextStyle(
                                fontSize: EdnaTheme.fontSmall,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatCredits(s.amount),
                            style: EdnaTheme.numbers(),
                          ),
                          SizedBox(
                            width: 40,
                            child: Text(
                              share(s.amount),
                              textAlign: TextAlign.end,
                              style: EdnaTheme.numbers(color: EdnaTheme.label),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A pie of [slices], each a colour and its share of the whole, clockwise
/// from the top.
class _PiePainter extends CustomPainter {
  const _PiePainter(this.slices);

  final List<(Color, double)> slices;

  @override
  void paint(final Canvas canvas, final Size size) {
    final circle = Offset.zero & size;
    final paint = Paint();
    var from = -math.pi / 2;
    final edges = <double>[];
    for (final (color, share) in slices) {
      final sweep = share * 2 * math.pi;
      canvas.drawArc(circle, from, sweep, true, paint..color = color);
      edges.add(from);
      from += sweep;
    }
    if (slices.length < 2) return;
    // A gap between the slices.
    paint
      ..color = EdnaTheme.panelBg
      ..strokeWidth = 1.5;
    for (final edge in edges) {
      canvas.drawLine(
        circle.center,
        circle.center + Offset.fromDirection(edge, size.width / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(final _PiePainter oldDelegate) =>
      !listEquals(oldDelegate.slices, slices);
}
