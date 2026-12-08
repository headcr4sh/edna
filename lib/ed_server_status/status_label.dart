import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

import './ed_server_status.dart';

class ServerStatusLabel extends StatelessWidget {
  final ServerStatus status;

  ServerStatusLabel({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.all(0),
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),

      decoration: BoxDecoration(
        color: status.isGood
            ? EdnaTheme.ok
            : status.isMaintenance
            ? EdnaTheme.danger
            : EdnaTheme.warn,
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          Text(tr('Server status:'), style: TextStyle(color: Colors.white)),
          Text(
            tr(status.status ?? 'Unknown'),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          Icon(
            status.isGood
                ? Icons.cloud_done_outlined
                : status.isMaintenance
                ? Icons.cloud_off_rounded
                : Icons.question_mark_outlined,
            color: Colors.white,
            size: 16.0,
          ),
        ],
      ),
    );
  }
}
