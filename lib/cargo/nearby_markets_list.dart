import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// The answer of a [NearbyQuery]: a line per station with what it pays or
/// asks, its stock when [buying], how far it is, and a button which copies
/// the name of its system for the galaxy map.
class NearbyMarketsList extends StatelessWidget {
  const NearbyMarketsList({
    super.key,
    required this.answer,
    required this.none,
    this.buying = false,
    this.showSource = true,
    this.rowStyle,
  });

  final Future<List<NearbyMarket>> answer;

  /// Said when no station is found.
  final String none;
  final bool buying;
  final bool showSource;
  final TextStyle? rowStyle;

  @override
  Widget build(final BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return FutureBuilder<List<NearbyMarket>>(
      future: answer,
      builder: (final context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(8),
            child: LinearProgressIndicator(),
          );
        }
        if (snap.hasError) {
          return Text(tr('Spansh cannot be reached right now.'), style: small);
        }
        final found = snap.data ?? const [];
        if (found.isEmpty) {
          return Text(none, key: const ValueKey('nearby-none'), style: small);
        }
        return Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final m in found)
                Row(
                  key: ValueKey('nearby-${m.station}'),
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: [
                            formatCredits(m.price),
                            if (buying && m.supply != null)
                              formatNumber(m.supply!),
                            m.station,
                            m.system,
                            tr('{ly} ly', {'ly': m.distanceLy.round()}),
                            if (m.arrivalLs != null)
                              '${formatNumber(m.arrivalLs!.round())} ls',
                            if (buying && m.largePad == false)
                              tr('no large pad'),
                          ].join('  ·  '),
                          children: [
                            if (m.updated case final updated?)
                              TextSpan(
                                text:
                                    '  ·  ${tr('as of {date}', {'date': formatDate(updated)})}',
                                style: small,
                              ),
                          ],
                        ),
                        style: rowStyle ?? small,
                      ),
                    ),
                    IconButton(
                      key: ValueKey('nearby-copy-${m.station}'),
                      icon: const Icon(Icons.copy, size: 16),
                      tooltip: tr('Copy the system name'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: m.system)),
                    ),
                  ],
                ),
              if (showSource)
                Text(
                  tr(
                    'Market data from Spansh (spansh.co.uk), as players '
                    'uploaded it to EDDN.',
                  ),
                  style: small,
                ),
            ],
          ),
        );
      },
    );
  }
}
