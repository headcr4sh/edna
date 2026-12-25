import 'package:edna/codex/codex.dart' show landingPadOf;
import 'package:edna/colonisation/construction_markets.dart';
import 'package:edna/colonisation/construction_prices.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

class MarketSearchButton extends StatefulWidget {
  const MarketSearchButton({
    super.key,
    required this.system,
    required this.needs,
    this.data,
  });
  final RemoteData? data;
  final String system;
  final Map<String, ({String name, int quantity})> needs;

  @override
  State<MarketSearchButton> createState() => _MarketSearchButtonState();
}

class _MarketSearchButtonState extends State<MarketSearchButton> {
  bool _loading = false;

  Future<void> _search() async {
    setState(() => _loading = true);
    final system = widget.system;
    final needs = widget.needs;
    final route = ModalRoute.of(context);
    bool cancelled() =>
        !mounted || widget.system != system || route?.isCurrent == false;
    try {
      final result = await findConstructionMarkets(
        system: system,
        pad: landingPadOf(SessionStorage().ship?.ship),
        needs: needs,
        data: widget.data,
        cancelled: cancelled,
      );
      if (!mounted || cancelled()) return;
      showDialog<void>(
        context: context,
        builder: (_) => _MarketsDialog(system, result),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr('Search'),
    onPressed: _loading || widget.needs.isEmpty || widget.system.isEmpty
        ? null
        : _search,
    icon: _loading
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.search),
  );
}

class _MarketsDialog extends StatelessWidget {
  const _MarketsDialog(this.system, this.result);
  final String system;
  final MarketSearchResult result;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Dialog(
      backgroundColor: EdnaTheme.panelBg,
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 820,
        child: DefaultTabController(
          length: 2,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${tr('Shopping list')}  ·  $system',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: EdnaTheme.orange,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Close'),
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              TabBar(
                tabs: [
                  Tab(text: tr('Suggested stops')),
                  Tab(text: tr('All results')),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    for (final suggested in [true, false])
                      ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        key: PageStorageKey(suggested),
                        itemCount:
                            (suggested
                                ? result.stops
                                : result.stations.length) +
                            1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (result.failed)
                                  Text(
                                    tr('Spansh cannot be reached right now.'),
                                    style: TextStyle(color: EdnaTheme.warn),
                                  ),
                                if (result.shortfall.isNotEmpty)
                                  Text(
                                    '${tr('Not covered')} · ${result.shortfall.entries.map((e) => "${e.key} ${formatNumber(e.value)}").join('  ·  ')}',
                                    style: TextStyle(color: EdnaTheme.warn),
                                  ),
                              ],
                            );
                          }

                          return _market(
                            context,
                            result.stations[index - 1],
                            now,
                            suggested,
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _copy(String name) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          name,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      IconButton(
        tooltip: tr('Copy'),
        icon: const Icon(Icons.copy, size: 16),
        visualDensity: VisualDensity.compact,
        onPressed: () => Clipboard.setData(ClipboardData(text: name)),
      ),
    ],
  );

  String _stationName(SupplyMarket station) {
    final body = station.surfaceBody;
    if (body == null) return station.station;
    final prefix = '${station.system} ';
    var label = body;
    if (body.toLowerCase().startsWith(prefix.toLowerCase())) {
      label = body.substring(prefix.length).trim();
      if (RegExp(r'^(?:[A-Z]+ )?\d+(?: [a-z])+$').hasMatch(label)) {
        label = label.replaceAll(RegExp(r' (?=[a-z])'), '');
      }
    }
    return tr('{station} (on {body})', {
      'station': station.station,
      'body': label,
    });
  }

  Widget _market(
    BuildContext context,
    SupplyMarket station,
    DateTime now,
    bool suggested,
  ) {
    final buy = station.buy;
    final age = station.updated;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(color: EdnaTheme.panelBorder, height: 20),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _copy(station.system),
            Text(
              _stationName(station),
              style: TextStyle(
                color: EdnaTheme.orange,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              [
                tr('{ly} ly', {'ly': formatDecimal(station.distance)}),
                if (station.arrival case final ls?)
                  '${formatNumber(ls.round())} ls',
                age == null ? tr('Unknown') : formatAge(age, now),
              ].join('  ·  '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, bounds) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: bounds.maxWidth),
              child: Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                columnWidths: const {0: IntrinsicColumnWidth(flex: 1)},
                children: [
                  _line([
                    tr('Commodity'),
                    if (suggested) tr('To buy'),
                    tr('Available'),
                    tr('Price'),
                    tr('Average'),
                  ], header: true),
                  for (final offer in station.offers)
                    if (!suggested || buy.containsKey(offer.symbol))
                      _line([
                        offer.name,
                        if (suggested) formatNumber(buy[offer.symbol]!),
                        formatNumber(offer.stock),
                        formatCredits(offer.price),
                        if (constructionPrices[offer.symbol] case final mean?)
                          formatCredits(mean)
                        else
                          '–',
                      ]),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  TableRow _line(List<String> cells, {bool header = false}) => TableRow(
    children: [
      for (var i = 0; i < cells.length; i++)
        Padding(
          padding: EdgeInsets.only(left: i == 0 ? 0 : 16, top: 3),
          child: Text(
            cells[i],
            textAlign: i == 0 ? TextAlign.left : TextAlign.right,
            style: TextStyle(
              color: header ? EdnaTheme.textMediumEmphasis : Colors.white,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
    ],
  );
}
