import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnSystemMap;
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// A system named in a list over the system map: a tap on [title] shows it
/// there, the button copies its [name] for the galaxy map of the game.
class SystemNameRow extends StatelessWidget {
  const SystemNameRow({
    super.key,
    required this.name,
    required this.title,
    this.address,
  });

  final String name;
  final String title;
  final String? address;

  @override
  Widget build(final BuildContext context) => Row(
    children: [
      Expanded(
        child: InkWell(
          onTap: () => showSystemOnSystemMap(name, address: address),
          child: Text(
            title,
            softWrap: false,
            style: TextStyle(
              color: EdnaTheme.orange,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      IconButton(
        icon: const Icon(Icons.copy),
        iconSize: 16,
        visualDensity: VisualDensity.compact,
        tooltip: tr('Copy the system name'),
        onPressed: () => Clipboard.setData(ClipboardData(text: name)),
      ),
    ],
  );
}
