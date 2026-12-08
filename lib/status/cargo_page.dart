import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:flutter/material.dart';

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
  const CargoView({super.key, required this.hold});

  final CargoHold hold;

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
        _Section(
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
        _Section(
          title: tr('Cargo'),
          children: [
            if (hold.items.isEmpty)
              Text(tr('The hold is empty.'), style: text.bodySmall),
            for (final item in hold.items)
              _ItemTile(
                item: item,
                offers: hold.offers[item.symbol] ?? const [],
                pricesKnown: hold.prices == CargoPrices.known,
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
  });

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
    return ExpansionTile(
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
  }
}

/// 1234567 as `1,234,567 CR`.
String formatCredits(final int credits) =>
    '${credits.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} CR';

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  // A Material, not a coloured box: the rows show their ink on it.
  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: EdnaTheme.panelBg,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: EdnaTheme.panelBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: EdnaTheme.orange,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      ),
    ),
  );
}
