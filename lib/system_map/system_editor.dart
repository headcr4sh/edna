import 'package:edna/data/remote_data.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/system_map/system_body.dart';
import 'package:material_ui/material_ui.dart';

class SystemEditButton extends StatelessWidget {
  const SystemEditButton(this.map, {super.key});

  final SystemMap map;

  @override
  Widget build(BuildContext context) {
    final address = map.addressKey;
    final level = map.reserveLevel;
    return IconButton(
      tooltip: [
        tr('Edit system'),
        if (level != null) '${tr('Resource reserves')} · ${tr(level)}',
      ].join('\n'),
      icon: const Icon(Icons.edit_outlined),
      onPressed: address == null ? null : () => _edit(context, address),
    );
  }

  Future<void> _edit(BuildContext context, String address) async {
    final current = map.reserveLevel;
    var level = current;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(map.name),
        content: SizedBox(
          width: 360,
          child: DropdownButtonFormField<String>(
            initialValue: current ?? '',
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Resource reserves')),
            items: [
              if (map.bodyReserveLevel == null)
                DropdownMenuItem(value: '', child: Text(tr('Unknown'))),
              for (final value in resourceReserveLevels)
                DropdownMenuItem(value: value, child: Text(tr(value))),
            ],
            onChanged: (value) => level = value == '' ? null : value,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    if (confirmed != true || current == level || !context.mounted) return;
    try {
      if (await RemoteData.instance.get(DataKind.editSystemReserves, {
            'address': address,
            'reserveLevel': level,
          }) ==
          true) {
        return;
      }
    } on Object {
      // The server might no longer be reachable.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Could not update resource reserves.'))),
      );
    }
  }
}
