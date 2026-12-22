import 'package:material_ui/material_ui.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_loader.dart';

/// An [EliteLoader] with a message below it, for a page which is loading.
class EliteSpinner extends StatelessWidget {
  final String? message;
  final double size;

  const EliteSpinner({super.key, this.message, this.size = 90.0});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          EliteLoader(size: size),
          const SizedBox(height: 24),
          Text(
            (message ?? tr('Loading...')).toUpperCase(),
            style: TextStyle(
              color: EdnaTheme.orange,
              fontSize: EdnaTheme.fontSmall,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Please stand by').toUpperCase(),
            style: const TextStyle(
              color: EdnaTheme.textDisabled,
              fontSize: EdnaTheme.fontTiny,
              letterSpacing: 1,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
