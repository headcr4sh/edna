import 'package:edna/app_settings.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/market_search_button.dart';
import 'package:edna/colonisation/construction_supplies.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/stacked_bar.dart';
import 'package:material_ui/material_ui.dart';

class SystemShoppingPanel extends StatefulWidget {
  const SystemShoppingPanel({
    super.key,
    required this.system,
    this.address,
    required this.colonies,
    required this.supplies,
    required this.onClose,
  });

  final String system;
  final String? address;
  final ColonisationState colonies;
  final ConstructionSupplies supplies;
  final VoidCallback onClose;

  @override
  State<SystemShoppingPanel> createState() => _SystemShoppingPanelState();
}

class _SystemShoppingPanelState extends State<SystemShoppingPanel> {
  String _selection = EdnaAppSettings().shoppingSystem;
  Set<String> _pending = {};
  Map<String, String?> _resolved = {};

  @override
  void initState() {
    super.initState();
    _loadNames();
  }

  @override
  void didUpdateWidget(SystemShoppingPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.colonies != oldWidget.colonies) _loadNames();
  }

  // Owned systems without an active depot may only have an address.
  Future<void> _loadNames() async {
    final missing = widget.colonies.ownedSystems.difference({
      for (final site in widget.colonies.depots)
        if (!site.failed && site.system != null && site.systemAddress != null)
          site.systemAddress.toString(),
    });
    if (setEquals(_pending, missing)) return;
    _pending = missing;
    _resolved = {};
    if (missing.isEmpty) return;
    try {
      final systems = await GalaxyStars().byAddresses(missing);
      if (!mounted || _pending != missing) return;
      setState(
        () => _resolved = {
          for (final system in systems) system.name: system.addressKey,
        },
      );
    } on Exception {
      // The locally known depots remain available while disconnected.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colonies = widget.colonies;
    final systems = <String, String?>{
      ..._resolved,
      if (colonies.claim case final claim?)
        claim.system: claim.address?.toString(),
      for (final site in colonies.depots)
        if (!site.failed && site.system != null && site.system!.isNotEmpty)
          site.system!: site.systemAddress?.toString(),
    };
    final options = {
      'all': tr('All'),
      'current': tr('Current'),
      for (final name in systems.keys.toList()..sort()) 'system:$name': name,
    };
    final selected = options.containsKey(_selection) ? _selection : 'current';
    final all = selected == 'all';
    final named = selected.startsWith('system:');
    final system = named ? options[selected]! : widget.system;
    final address = named ? systems[system] : widget.address;
    final supplies = widget.supplies;
    final side = EdnaTheme.frameSide(color: EdnaTheme.orange);
    final items = supplies.systemDemand(
      colonies,
      system: all ? null : system,
      address: address,
    );
    const inset = EdgeInsets.fromLTRB(14, 0, 14, 14);
    return Material(
      color: EdnaTheme.panelBg,
      shape: Border(top: side, right: side, bottom: side),
      elevation: 12,
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) => IntrinsicWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 14, right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 20),
                            child: Text(
                              tr('Shopping list'),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ),
                          PopupMenuButton<String>(
                            initialValue: selected,
                            onSelected: (value) {
                              EdnaAppSettings().shoppingSystem = value;
                              setState(() => _selection = value);
                            },
                            itemBuilder: (_) => [
                              for (final entry in options.entries)
                                PopupMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    options[selected]!,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const Icon(Icons.arrow_drop_down),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    MarketSearchButton(
                      allSystems: all,
                      system: system,
                      address: address,
                      needs: supplies.needs(items),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: tr('Close'),
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: inset,
                  child: items.isEmpty
                      ? Center(child: Text(tr('None')))
                      : _table(
                          context,
                          items,
                          constraints.maxWidth - inset.horizontal,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _table(
    BuildContext context,
    List<ConstructionResource> items,
    double available,
  ) {
    const gap = 16.0;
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
    var nameWidth = 0.0;
    for (final name in [tr('Commodity'), for (final row in rows) row.name]) {
      painter.text = TextSpan(
        text: name,
        style: DefaultTextStyle.of(context).style,
      );
      painter.layout();
      if (painter.width > nameWidth) nameWidth = painter.width.ceilToDouble();
    }
    painter.dispose();

    Widget line(Widget name, List<String> values) => Row(
      spacing: gap,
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
    final table = Column(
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
    );
    // A horizontal viewport removes the width constraint. Only use one
    // when the columns cannot fit even at the panel's maximum width.
    final required = widths.fold<double>(nameWidth, (sum, w) => sum + gap + w);
    if (required <= available) return table;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(width: required, child: table),
    );
  }

  ({String name, List<String> values, StackedBar bar}) _row(
    ConstructionResource item,
  ) {
    final supplies = widget.supplies;
    final ship = supplies.hold[item.symbol] ?? 0;
    final carrier = supplies.carrier?[item.symbol] ?? 0;
    final buy = supplies.toBuy(item);
    // Reserve the ship's share before drawing the carrier segment first.
    final aboard = ship.clamp(0, item.remaining);
    final onCarrier = carrier.clamp(0, item.remaining - aboard);
    return (
      name: tr(item.name),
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
          (onCarrier / item.required, EdnaTheme.info),
          (aboard / item.required, EdnaTheme.ok),
        ],
      ),
    );
  }
}
