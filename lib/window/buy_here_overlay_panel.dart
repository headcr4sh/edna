import 'package:edna/l10n/numbers.dart' show formatNumber;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/window/overlay_panel.dart';
import 'package:material_ui/material_ui.dart';

typedef BuyHereItem = ({String name, int need});

/// The construction shopping list in the station services layer.
class BuyHereOverlayPanel extends StatelessWidget {
  const BuyHereOverlayPanel({super.key, required this.items});

  final List<BuyHereItem> items;

  @override
  Widget build(final BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerRight,
    child: IntrinsicWidth(
      child: OverlayPanel(
        title: tr('Buy here'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('For all enabled construction sites'),
                style: const TextStyle(color: OverlayStyle.muted),
              ),
              const SizedBox(height: 6),
              Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                columnWidths: const {0: IntrinsicColumnWidth(flex: 1)},
                children: [
                  for (final (:name, :need) in items)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(name, softWrap: false),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            12,
                            2,
                            0,
                            2,
                          ),
                          child: Text(
                            formatNumber(need),
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
