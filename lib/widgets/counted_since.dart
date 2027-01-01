import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Tells that sums made from the journal count from [since] on, because older
/// journals are missing; `null` if none are.
Widget? countedSince(final DateTime? since) => since == null
    ? null
    : Text(
        tr('Counted since {date}: older journals are missing.', {
          'date': formatDate(since),
        }),
        key: const ValueKey('counted-since'),
        style: TextStyle(color: EdnaTheme.label),
      );
