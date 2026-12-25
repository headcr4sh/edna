import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/market_search_button.dart';
import 'package:edna/colonisation/construction_supplies.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/stacked_bar.dart';
import 'package:material_ui/material_ui.dart';

class SystemShoppingPanel extends StatelessWidget {
  const SystemShoppingPanel({
    super.key,
    required this.system,
    required this.sites,
    required this.supplies,
    required this.onClose,
  });

  final String system;
  final List<ConstructionDepot> sites;
  final ConstructionSupplies supplies;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final side = EdnaTheme.frameSide(color: EdnaTheme.orange);
    final items = ConstructionSupplies.systemDemand(sites);
    return Material(
      color: EdnaTheme.panelBg,
      shape: Border(top: side, right: side, bottom: side),
      elevation: 12,
      clipBehavior: Clip.antiAlias,
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 14, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Shopping list'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  MarketSearchButton(
                    system: system,
                    needs: {
                      for (final item in items)
                        if (supplies.toBuy(item) > 0)
                          item.symbol: (
                            name: item.name,
                            quantity: supplies.toBuy(item),
                          ),
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: tr('Close'),
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: items.isEmpty
                    ? Text(tr('None'))
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Builder(
                          builder: (context) => _table(context, items),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _table(BuildContext context, List<ConstructionResource> items) {
    final headers = [tr('Missing'), tr('Carrier'), tr('Ship'), tr('To buy')];
    final colors = [
      EdnaTheme.orange,
      EdnaTheme.info,
      EdnaTheme.ok,
      Colors.white,
    ];
    final rows = [for (final item in items) _row(item)];
    final style = DefaultTextStyle.of(
      context,
    ).style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    final widths = List.filled(headers.length, 0.0);
    for (final values in [headers, for (final row in rows) row.values]) {
      for (var i = 0; i < values.length; i++) {
        painter.text = TextSpan(text: values[i], style: style);
        painter.layout();
        if (painter.width > widths[i]) widths[i] = painter.width.ceilToDouble();
      }
    }
    painter.dispose();

    Widget line(Widget name, List<String> values) => Row(
      spacing: 16,
      children: [
        Expanded(child: name),
        for (var i = 0; i < values.length; i++)
          SizedBox(
            width: widths[i],
            child: Text(
              values[i],
              textAlign: TextAlign.right,
              style: style.copyWith(color: colors[i]),
            ),
          ),
      ],
    );
    return IntrinsicWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(Text(tr('Commodity')), headers),
          for (final row in rows) ...[
            const SizedBox(height: 6),
            line(
              Text(row.name, style: const TextStyle(color: Colors.white)),
              row.values,
            ),
            const SizedBox(height: 2),
            row.bar,
          ],
        ],
      ),
    );
  }

  ({String name, List<String> values, StackedBar bar}) _row(
    ConstructionResource item,
  ) {
    final ship = supplies.hold[item.symbol] ?? 0;
    final carrier = supplies.carrier?[item.symbol] ?? 0;
    final buy = supplies.toBuy(item);
    return (
      name: item.name,
      values: [
        formatNumber(item.remaining),
        supplies.carrier == null ? '–' : formatNumber(carrier),
        formatNumber(ship),
        formatNumber(buy),
      ],
      bar: StackedBar(
        height: 2,
        parts: [
          (
            item.provided / item.required,
            EdnaTheme.orange.withValues(alpha: 0.7),
          ),
          (carrier / item.required, EdnaTheme.info),
          (ship / item.required, EdnaTheme.ok),
        ],
      ),
    );
  }
}
