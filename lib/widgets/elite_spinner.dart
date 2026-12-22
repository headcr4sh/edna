import 'dart:async' show Timer;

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

/// An [EliteSpinner] for what is mostly there at once, e.g. kept on disk: it
/// shows up only after a moment, so that it does not flash.
class LateSpinner extends StatefulWidget {
  const LateSpinner({super.key, this.message, this.size = 90.0});

  final String? message;
  final double size;

  @override
  State<LateSpinner> createState() => _LateSpinnerState();
}

class _LateSpinnerState extends State<LateSpinner> {
  bool _late = false;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(
      const Duration(milliseconds: 300),
      () => setState(() => _late = true),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => _late
      ? EliteSpinner(message: widget.message, size: widget.size)
      : const SizedBox.shrink();
}
