import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/ship/module_names.dart';
import 'package:edna/station/station_services.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/hud_search.dart';
import 'package:material_ui/material_ui.dart';

/// What the docked station sells: modules and ships, searchable.
class StationPage extends StatelessWidget {
  const StationPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => StationView(services: session.station),
      ),
    );
  }
}

/// How the market is ordered.
enum MarketSort { name, sell, buy, mean }

class StationView extends StatefulWidget {
  const StationView({super.key, required this.services});

  final StationServices services;

  @override
  State<StationView> createState() => _StationViewState();
}

class _StationViewState extends State<StationView> {
  String _query = '';
  MarketSort _sort = MarketSort.name;

  @override
  Widget build(final BuildContext context) {
    final s = widget.services;
    if (s.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr(
              'Dock at a station and open the outfitting or the shipyard to '
              'see what it sells. Logged in at Frontier, it shows as soon as '
              'you dock.',
            ),
            textAlign: TextAlign.center,
            key: const ValueKey('station-empty'),
          ),
        ),
      );
    }
    final q = _query.trim().toLowerCase();
    final modules =
        [for (final m in s.modules) (name: moduleName(m.item), price: m.price)]
            .where((m) => q.isEmpty || m.name.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final ships =
        [
            for (final x in s.ships)
              (
                name: shipTypeName(x.ship),
                price: x.price,
                unavailable: x.unavailable,
              ),
          ].where((m) => q.isEmpty || m.name.toLowerCase().contains(q)).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final market = [
      for (final m in s.market)
        if (q.isEmpty ||
            m.name.toLowerCase().contains(q) ||
            (m.category ?? '').toLowerCase().contains(q))
          m,
    ]..sort(sortMarket(_sort));
    return ListView(
      key: const PageStorageKey('station'),
      padding: const EdgeInsets.all(12),
      children: [
        if (s.station != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              [?s.station, ?s.system].join(' · '),
              style: TextStyle(color: EdnaTheme.orange),
            ),
          ),
        HudSearchField(
          key: const ValueKey('station-search'),
          hintText: tr('Search'),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 8),
        if (s.market.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('station-market'),
            title: tr('Market'),
            children: [
              SegmentedButton<MarketSort>(
                key: const ValueKey('market-sort'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: MarketSort.name,
                    label: Text(tr('Name')),
                  ),
                  ButtonSegment(
                    value: MarketSort.sell,
                    label: Text(tr('Sells for')),
                  ),
                  ButtonSegment(
                    value: MarketSort.buy,
                    label: Text(tr('Costs')),
                  ),
                  ButtonSegment(
                    value: MarketSort.mean,
                    label: Text(tr('vs. mean')),
                  ),
                ],
                selected: {_sort},
                onSelectionChanged: (v) => setState(() => _sort = v.first),
              ),
              for (final m in market)
                // Not a ListTile: its trailing side may not shrink, and the
                // prices take the whole width of a phone.
                Padding(
                  key: ValueKey('market-${m.symbol}'),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.name),
                            Text(
                              [
                                ?m.category,
                                if (m.forSale)
                                  tr('stock {n}', {'n': formatNumber(m.stock)}),
                                if (m.wanted)
                                  tr('demand {count}', {
                                    'count': formatNumber(m.demand),
                                  }),
                              ].join(' · '),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (m.forSale)
                              Text(
                                '${tr('Costs')} ${formatCredits(m.buyPrice)}',
                                textAlign: TextAlign.end,
                              ),
                            if (m.wanted)
                              Text(
                                '${tr('Sells for')} ${formatCredits(m.sellPrice)}'
                                '${m.sellVsMean == null ? '' : ' (${m.sellVsMean! > 0 ? '+' : ''}${m.sellVsMean} %)'}',
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                  color: (m.sellVsMean ?? 0) > 0
                                      ? EdnaTheme.ok
                                      : null,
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
        if (ships.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('station-ships'),
            title: tr('Shipyard'),
            children: [
              if (s.shipsFromFrontier) _frontierNote(context, 'station-ships'),
              for (final x in ships)
                _line(
                  x.name,
                  x.price,
                  ValueKey('station-ship-${x.name}'),
                  // Frontier's reason, in English as it sends it.
                  note: switch (x.unavailable) {
                    null => null,
                    'Insufficient Rank' => tr('Your navy rank is too low'),
                    '' => tr('Not for you to buy'),
                    final reason => reason,
                  },
                ),
            ],
          ),
        if (modules.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('station-modules'),
            title: tr('Outfitting'),
            children: [
              if (s.modulesFromFrontier)
                _frontierNote(context, 'station-modules'),
              for (final m in modules)
                _line(m.name, m.price, ValueKey('station-module-${m.name}')),
            ],
          ),
      ],
    );
  }

  Widget _line(
    final String name,
    final int price,
    final Key key, {
    final String? note,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: note == null
              ? Text(name)
              : Text.rich(
                  TextSpan(
                    text: name,
                    children: [
                      TextSpan(
                        text: ' · $note',
                        style: TextStyle(color: EdnaTheme.danger),
                      ),
                    ],
                  ),
                ),
        ),
        Text(formatCredits(price)),
      ],
    ),
  );

  /// Says that a list is Frontier's, not what the game showed.
  Widget _frontierNote(final BuildContext context, final String key) => Padding(
    key: ValueKey('$key-frontier'),
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      tr(
        'From the Frontier Companion API, at base prices: the game may '
        'give you a discount. Open it in the game for its own list.',
      ),
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

/// The order of [sort]: names A to Z, prices and the position to the mean
/// price highest first.
int Function(MarketItem, MarketItem) sortMarket(final MarketSort sort) =>
    switch (sort) {
      MarketSort.name => (a, b) => a.name.compareTo(b.name),
      MarketSort.sell =>
        (a, b) => b.sellPrice != a.sellPrice
            ? b.sellPrice.compareTo(a.sellPrice)
            : a.name.compareTo(b.name),
      MarketSort.buy =>
        (a, b) => b.buyPrice != a.buyPrice
            ? b.buyPrice.compareTo(a.buyPrice)
            : a.name.compareTo(b.name),
      MarketSort.mean => (a, b) {
        final c = (b.sellVsMean ?? -1000).compareTo(a.sellVsMean ?? -1000);
        return c != 0 ? c : a.name.compareTo(b.name);
      },
    };
