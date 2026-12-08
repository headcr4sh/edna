import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// What is in the hold of the ship and what it fetches at the stations of the
/// current system, see `CargoService`.
class CargoPage extends StatelessWidget {
  const CargoPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          return CargoView(hold: session.cargo ?? const CargoHold());
        },
      ),
    );
  }
}

class CargoView extends StatelessWidget {
  const CargoView({super.key, required this.hold, this.nearby});

  final CargoHold hold;

  /// Looks up where [commodity] sells best around [system]; Spansh if not
  /// given.
  final Future<List<NearbySell>> Function(String commodity, String system)?
  nearby;

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    final capacity = hold.capacity;
    final note = switch (hold.prices) {
      _ when hold.items.every((i) => !i.forSale) => null,
      CargoPrices.loading => tr('Asking EDSM for the markets of {system}…', {
        'system': hold.system,
      }),
      CargoPrices.unavailable => tr('EDSM cannot be reached right now.'),
      CargoPrices.none when hold.system == null => tr(
        'Prices follow once the system is known.',
      ),
      _ => null,
    };
    return ListView(
      key: const PageStorageKey('cargo'),
      padding: const EdgeInsets.all(12),
      children: [
        EdnaPanel(
          title: tr('Hold'),
          children: [
            Text(
              capacity == null
                  ? tr('{used} t', {'used': hold.used})
                  : tr('{used} of {capacity} t', {
                      'used': hold.used,
                      'capacity': capacity,
                    }),
              key: const ValueKey('cargo-used'),
              style: text.titleMedium,
            ),
            if (capacity != null && capacity > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(
                  value: (hold.used / capacity).clamp(0.0, 1.0),
                  color: EdnaTheme.orange,
                  backgroundColor: EdnaTheme.panelBorder,
                ),
              ),
            if (hold.value > 0)
              Text(
                tr('Worth {credits} in {system}', {
                  'credits': formatCredits(hold.value),
                  'system': hold.system,
                }),
                key: const ValueKey('cargo-value'),
                style: text.bodySmall,
              ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(note, style: text.bodySmall),
              ),
          ],
        ),
        EdnaPanel(
          title: tr('Cargo'),
          children: [
            if (hold.items.isEmpty)
              Text(tr('The hold is empty.'), style: text.bodySmall),
            for (final item in hold.items)
              _ItemTile(
                item: item,
                offers: hold.offers[item.symbol] ?? const [],
                pricesKnown: hold.prices == CargoPrices.known,
                system: hold.system,
                nearby: nearby,
              ),
          ],
        ),
      ],
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.item,
    required this.offers,
    required this.pricesKnown,
    this.system,
    this.nearby,
  });

  final String? system;
  final Future<List<NearbySell>> Function(String commodity, String system)?
  nearby;

  final CargoItem item;
  final List<CargoOffer> offers;
  final bool pricesKnown;

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    final best = offers.firstOrNull;
    final badges = [
      if (item.missionId != null) tr('mission'),
      if (item.stolen > 0) tr('{count} stolen', {'count': item.stolen}),
    ];
    final subtitle = !item.forSale
        ? tr('Delivered for the mission, not sold.')
        : best != null
        ? tr('{price}/t at {station}', {
            'price': formatCredits(best.sellPrice),
            'station': best.station,
          })
        : pricesKnown
        ? tr('No market of the system buys it.')
        : null;
    final tile = ExpansionTile(
      key: ValueKey('cargo-${item.symbol}'),
      dense: true,
      tilePadding: EdgeInsets.zero,
      enabled: offers.length > 1,
      showTrailingIcon: offers.length > 1,
      title: Text(
        '${item.count} t  ${item.name}'
        '${badges.isEmpty ? '' : '  (${badges.join(', ')})'}',
      ),
      subtitle: subtitle == null ? null : Text(subtitle, style: text.bodySmall),
      childrenPadding: const EdgeInsets.only(left: 16, bottom: 6),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final o in offers)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              [
                '${formatCredits(o.sellPrice)}/t',
                o.station,
                if (o.distanceLs != null) '${o.distanceLs!.round()} ls',
                if (o.demand != null) tr('demand {count}', {'count': o.demand}),
                if (o.live) tr('live'),
              ].join('  ·  '),
              style: text.bodySmall,
            ),
          ),
      ],
    );
    if (!item.forSale || system == null) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tile,
        _NearbyBest(
          key: ValueKey('nearby-${item.symbol}'),
          commodity: item.name,
          system: system!,
          lookup: nearby,
        ),
      ],
    );
  }
}

/// A button which asks where the commodity sells best around the system and
/// lists the answer.
class _NearbyBest extends StatefulWidget {
  const _NearbyBest({
    super.key,
    required this.commodity,
    required this.system,
    this.lookup,
  });

  final String commodity;
  final String system;
  final Future<List<NearbySell>> Function(String commodity, String system)?
  lookup;

  @override
  State<_NearbyBest> createState() => _NearbyBestState();
}

class _NearbyBestState extends State<_NearbyBest> {
  Future<List<NearbySell>>? _answer;

  void _ask() => setState(() {
    final lookup = widget.lookup;
    _answer = lookup != null
        ? lookup(widget.commodity, widget.system)
        : NearbyQuery(widget.commodity, widget.system).fetch();
  });

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    final answer = _answer;
    if (answer == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('nearby-ask'),
          onPressed: _ask,
          icon: const Icon(Icons.travel_explore, size: 18),
          label: Text(tr('Best price nearby')),
        ),
      );
    }
    return FutureBuilder<List<NearbySell>>(
      future: answer,
      builder: (final context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(8),
            child: LinearProgressIndicator(),
          );
        }
        if (snap.hasError) {
          return Text(
            tr('Spansh cannot be reached right now.'),
            style: text.bodySmall,
          );
        }
        final best = snap.data ?? const [];
        if (best.isEmpty) {
          return Text(
            tr('No station nearby is known to buy it.'),
            key: const ValueKey('nearby-none'),
            style: text.bodySmall,
          );
        }
        return Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final b in best)
                Text(
                  [
                    '${formatCredits(b.price)}/t',
                    b.station,
                    b.system,
                    tr('{ly} ly', {'ly': b.distanceLy.round()}),
                    if (b.arrivalLs != null) '${b.arrivalLs!.round()} ls',
                  ].join('  ·  '),
                  key: ValueKey('nearby-${b.station}'),
                  style: text.bodySmall,
                ),
            ],
          ),
        );
      },
    );
  }
}
