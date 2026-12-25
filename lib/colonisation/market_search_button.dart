import 'dart:async';

import 'package:edna/codex/codex.dart' show landingPadOf;
import 'package:edna/colonisation/construction_markets.dart';
import 'package:edna/colonisation/construction_prices.dart';
import 'package:edna/station/station_services.dart';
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
    this.address,
    this.allSystems = false,
    required this.needs,
    this.data,
  });
  final bool allSystems;
  final RemoteData? data;
  final String system;
  final String? address;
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
    final address = widget.address;
    final allSystems = widget.allSystems;
    final route = ModalRoute.of(context);
    bool cancelled() =>
        !mounted ||
        widget.system != system ||
        widget.allSystems != allSystems ||
        route?.isCurrent == false;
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
        builder: (_) => _MarketsDialog(system, address, allSystems, result),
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

class _MarketsDialog extends StatefulWidget {
  const _MarketsDialog(this.system, this.address, this.allSystems, this.plan);
  final bool allSystems;
  final String system;
  final String? address;
  final MarketSearchResult plan;

  @override
  State<_MarketsDialog> createState() => _MarketsDialogState();
}

class _MarketsDialogState extends State<_MarketsDialog> {
  final session = SessionStorage();
  final visits = <int, StationServices>{};
  late final Timer _ageTimer;
  Object? _previous;
  late MarketSearchResult result;

  @override
  void initState() {
    super.initState();
    _ageTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => setState(() {}),
    );
    session.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    _ageTimer.cancel();
    session.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    final station = session.station;
    final inputs = (
      session.colonisation,
      session.cargo,
      session.fleetCarrier,
      station,
    );
    if (_previous == inputs) return;
    _previous = inputs;
    final id = station.marketId;
    if (id != null &&
        station.marketUpdated != null &&
        widget.plan.stations.any((s) => s.marketId == id) &&
        !(visits[id]?.marketUpdated?.isAfter(station.marketUpdated!) ??
            false)) {
      visits[id] = station;
    }
    final sites = widget.allSystems
        ? session.colonisation.depots
        : session.colonisation.sitesFor(widget.system, widget.address);
    final supplies = session.constructionSupplies;
    final needs = supplies.needs(supplies.systemDemand(sites));
    setState(() => result = refreshMarkets(widget.plan, needs, visits));
  }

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
                        '${tr('Shopping list')}  ·  ${widget.system}',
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
                age == null
                    ? tr('Unknown')
                    : now.difference(age).inMinutes < 1
                    ? tr('Just now')
                    : formatAge(age, now),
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
                        offer.price > 0 ? formatCredits(offer.price) : '–',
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
