import 'package:edna/l10n/dates.dart';
import 'package:edna/cargo/cargo_model.dart' show CargoItem;
import 'package:edna/cargo/nearby_markets_list.dart';
import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/codex/codex.dart' show commodityNameOf, shipSpecOf;
import 'package:edna/codex/codex_detail_page.dart' show padSize;
import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/station/station_services.dart' show MarketItem;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Colonisation: the commander's claim and the construction sites they
/// docked at, with what each still needs next to what is in the hold and
/// what the market of the station they are docked at sells. See
/// `ColonisationTracker`.
class ColonisationPage extends StatelessWidget {
  const ColonisationPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          final cargo = session.cargo;
          final ship = session.ship?.ship;
          return ColonisationView(
            state: session.colonisation,
            hold: {
              for (final i in cargo?.items ?? const <CargoItem>[])
                if (i.forSale) i.symbol: i.count,
            },
            capacity: cargo?.capacity,
            pad: ship == null ? null : shipSpecOf(shipTypeName(ship))?.size,
            here: cargo?.system,
            market: session.station.market,
            marketStation: session.station.station,
            onRemove: (id) => ColonisationCommands.instance.run(
              ColonisationOp.remove,
              {'marketId': id},
            ),
          );
        },
      ),
    );
  }
}

class ColonisationView extends StatelessWidget {
  const ColonisationView({
    super.key,
    required this.state,
    this.hold = const {},
    this.capacity,
    this.pad,
    this.here,
    this.market = const [],
    this.marketStation,
    this.onRemove,
    this.nearby,
  });

  final ColonisationState state;

  /// Tons in the hold, by commodity symbol: the player's own, not mission
  /// cargo.
  final Map<String, int> hold;

  /// The cargo capacity of the ship.
  final int? capacity;

  /// The landing pad the ship needs: 1 small, 2 medium, 3 large.
  final int? pad;

  /// The system the player is in, where a site's system is not known.
  final String? here;

  /// Asks where to buy; Spansh if not given.
  final Future<List<NearbyMarket>> Function(NearbyQuery query)? nearby;

  /// The market of the station the player is docked at.
  final List<MarketItem> market;
  final String? marketStation;

  /// Removes the site of a market by hand; `null` offers no removing.
  final Future<void> Function(int marketId)? onRemove;

  @override
  Widget build(final BuildContext context) {
    final claim = state.claim;
    return ListView(
      key: const PageStorageKey('colonisation'),
      padding: const EdgeInsets.all(12),
      children: [
        if (state.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr(
                'No colonisation yet. Claim a system at a System Colonisation '
                'Ship, or dock at a construction site and open its depot: '
                'what it still needs shows here.',
              ),
              key: const ValueKey('colonisation-empty'),
              textAlign: TextAlign.center,
            ),
          ),
        if (claim != null) _claim(context, claim),
        if (_shopping() case final list when list.isNotEmpty)
          _shoppingList(context, list),
        for (final depot in state.depots) _depot(context, depot),
      ],
    );
  }

  Widget _claim(final BuildContext context, final ColonisationClaim claim) =>
      EdnaPanel(
        key: const ValueKey('colonisation-claim'),
        title: tr('Your claim'),
        children: [
          Text(claim.system, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                claim.beaconDeployed ? Icons.check_circle : Icons.flag_outlined,
                size: 16,
                color: claim.beaconDeployed ? EdnaTheme.ok : EdnaTheme.warn,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  claim.beaconDeployed
                      ? tr('Beacon deployed: the primary port is being built.')
                      : tr(
                          'Fly there and deploy the colonisation beacon to '
                          'start building the primary port.',
                        ),
                ),
              ),
            ],
          ),
        ],
      );

  /// Asks whether to remove [d], and does.
  Future<void> _remove(
    final BuildContext context,
    final ConstructionDepot d,
  ) async {
    final name = d.station ?? tr('Construction site');
    final sure = await showDialog<bool>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(tr('Remove {site}?', {'site': name})),
        content: Text(
          d.active
              ? tr(
                  'The site is still being built. It comes back the next '
                  'time you open its depot.',
                )
              : tr('It comes back the next time you open its depot.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            key: const ValueKey('colonisation-remove-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Remove')),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    try {
      await onRemove!(d.marketId);
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  /// What the docked market sells that the current site still needs.
  List<(ConstructionResource, MarketItem)> _shopping() {
    final site = state.current;
    if (site == null || market.isEmpty) return const [];
    final bySymbol = {
      for (final m in market)
        if (m.forSale) m.symbol: m,
    };
    return [
      for (final r in site.missing)
        if (bySymbol[r.symbol] case final m?) (r, m),
    ];
  }

  Widget _shoppingList(
    final BuildContext context,
    final List<(ConstructionResource, MarketItem)> list,
  ) {
    final small = Theme.of(context).textTheme.bodySmall;
    return EdnaPanel(
      key: const ValueKey('colonisation-shopping'),
      title: marketStation == null
          ? tr('Buy here')
          : tr('Buy here: {station}', {'station': marketStation}),
      children: [
        Text(
          tr('What this market sells of what {site} still needs.', {
            'site': state.current!.station ?? tr('the construction site'),
          }),
          style: small,
        ),
        const SizedBox(height: 6),
        for (final (r, m) in list)
          Padding(
            key: ValueKey('colonisation-buy-${r.symbol}'),
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(child: Text(r.name)),
                Text(tr('{need} t needed', {'need': formatNumber(_toBuy(r))})),
                const SizedBox(width: 12),
                SizedBox(
                  width: 150,
                  child: Text(
                    '${formatCredits(m.buyPrice)} · '
                    '${tr('{stock} t', {'stock': formatNumber(m.stock)})}',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: m.stock < _toBuy(r) ? EdnaTheme.warn : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// What is still missing of [r] beyond what is in the hold already.
  int _toBuy(final ConstructionResource r) {
    final left = r.remaining - (hold[r.symbol] ?? 0);
    return left < 0 ? 0 : left;
  }

  Widget _depot(final BuildContext context, final ConstructionDepot d) {
    final text = Theme.of(context).textTheme;
    final missing = d.missing;
    final inHold = missing.fold(
      0,
      (a, r) =>
          a +
          ((hold[r.symbol] ?? 0) < r.remaining
              ? hold[r.symbol] ?? 0
              : r.remaining),
    );
    final cap = capacity;
    final trips = cap != null && cap > 0 && d.remaining > 0
        ? ((d.remaining - inHold) / cap).ceil()
        : null;
    final status = d.failed
        ? tr('Failed')
        : d.complete
        ? tr('Complete')
        : null;
    return EdnaPanel(
      key: ValueKey('colonisation-depot-${d.marketId}'),
      title: d.station ?? tr('Construction site'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status ??
                '${(d.progress * 100).clamp(0, 100).toStringAsFixed(1)} %',
            style: TextStyle(
              color: d.failed
                  ? EdnaTheme.danger
                  : d.complete
                  ? EdnaTheme.ok
                  : EdnaTheme.orange,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (onRemove != null)
            IconButton(
              key: ValueKey('colonisation-remove-${d.marketId}'),
              icon: const Icon(Icons.close, size: 18),
              tooltip: tr('Remove this site'),
              visualDensity: VisualDensity.compact,
              onPressed: () => _remove(context, d),
            ),
        ],
      ),
      children: [
        if (d.system != null) Text(d.system!, style: text.bodySmall),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: d.progress.clamp(0, 1).toDouble(),
          minHeight: 6,
          color: d.complete ? EdnaTheme.ok : EdnaTheme.orange,
          backgroundColor: EdnaTheme.panelBorder.withValues(alpha: 0.3),
        ),
        const SizedBox(height: 6),
        if (d.active)
          Text(
            [
              tr('{tons} t still needed', {'tons': formatNumber(d.remaining)}),
              if (inHold > 0)
                tr('{tons} t of it in the hold', {
                  'tons': formatNumber(inHold),
                }),
              if (trips != null)
                trips == 1
                    ? tr('1 more trip')
                    : tr('{n} more trips', {'n': formatNumber(trips)}),
            ].join('  ·  '),
            key: ValueKey('colonisation-summary-${d.marketId}'),
          ),
        if (d.delivered > 0)
          Text(
            tr('You delivered {tons} t', {'tons': formatNumber(d.delivered)}),
            style: text.bodySmall,
          ),
        Text(
          tr('As of {time}', {'time': _when(d.updated)}),
          style: text.bodySmall,
        ),
        if (d.active && missing.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final r in missing) _resource(context, r, d.system ?? here),
          if (d.resources.length > missing.length)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                tr('{done} of {all} commodities delivered in full', {
                  'done': d.resources.length - missing.length,
                  'all': d.resources.length,
                }),
                style: text.bodySmall,
              ),
            ),
        ],
      ],
    );
  }

  /// A commodity [r] the site still needs; opened, the nearest stations
  /// around [near] which sell enough of it.
  Widget _resource(
    final BuildContext context,
    final ConstructionResource r,
    final String? near,
  ) {
    final have = hold[r.symbol] ?? 0;
    final small = Theme.of(context).textTheme.bodySmall;
    final need = Padding(
      key: ValueKey('colonisation-need-${r.symbol}'),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(r.name)),
              if (have > 0) ...[
                Icon(Icons.inventory_2_outlined, size: 14, color: EdnaTheme.ok),
                const SizedBox(width: 4),
                Text(
                  tr('{tons} t aboard', {'tons': formatNumber(have)}),
                  key: ValueKey('colonisation-aboard-${r.symbol}'),
                  style: TextStyle(color: EdnaTheme.ok),
                ),
                const SizedBox(width: 12),
              ],
              Text(
                tr('{left} t missing of {all} t', {
                  'left': formatNumber(r.remaining),
                  'all': formatNumber(r.required),
                }),
              ),
            ],
          ),
          const SizedBox(height: 2),
          LinearProgressIndicator(
            value: r.required == 0 ? 1 : r.provided / r.required,
            minHeight: 3,
            color: EdnaTheme.orange.withValues(alpha: 0.7),
            backgroundColor: EdnaTheme.panelBorder.withValues(alpha: 0.3),
          ),
          if (r.payment > 0)
            Text(
              tr('Pays {credits} per ton', {
                'credits': formatCredits(r.payment),
              }),
              style: small,
            ),
        ],
      ),
    );
    if (near == null) return need;
    final toBuy = _toBuy(r);
    final cap = capacity;
    final query = NearbyQuery(
      commodityNameOf(r.symbol) ?? r.name,
      near,
      buying: true,
      // Enough for what is missing, or at least a full hold.
      minSupply: cap != null && cap > 0 && cap < toBuy
          ? cap
          : toBuy < 1
          ? 1
          : toBuy,
      pad: pad,
    );
    return ExpansionTile(
      key: ValueKey('colonisation-where-${r.symbol}'),
      dense: true,
      tilePadding: EdgeInsets.zero,
      title: need,
      childrenPadding: const EdgeInsets.only(bottom: 6),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            tr('Nearest stations to {system} with at least {tons} t', {
              'system': near,
              'tons': formatNumber(query.minSupply),
            }),
            if (pad != null) tr('{pad} landing pad', {'pad': padSize(pad!)}),
          ].join('  ·  '),
          style: small,
        ),
        _WhereToBuy(
          query: query,
          ask: nearby ?? (q) => q.fetch(),
          none: tr('No station nearby is known to sell enough of it.'),
        ),
      ],
    );
  }

  static String _when(final DateTime at) => formatDateTime(at);
}

/// Asks once, when the tile is opened, and lists the answer.
class _WhereToBuy extends StatefulWidget {
  const _WhereToBuy({
    required this.query,
    required this.ask,
    required this.none,
  });

  final NearbyQuery query;
  final Future<List<NearbyMarket>> Function(NearbyQuery query) ask;
  final String none;

  @override
  State<_WhereToBuy> createState() => _WhereToBuyState();
}

class _WhereToBuyState extends State<_WhereToBuy> {
  late final Future<List<NearbyMarket>> _answer = widget.ask(widget.query);

  @override
  Widget build(final BuildContext context) =>
      NearbyMarketsList(answer: _answer, none: widget.none, buying: true);
}
