import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/system_body.dart' show EdsmStatus;

/// Distinguish an unknown system from missing body scans or a failed request.
String? edsmBodyStatus(
  final EdsmStatus status,
  int listed,
  int known,
  int? total, {
  bool countsOnly = false,
}) {
  if (status == EdsmStatus.unknown) return null;
  if (status == EdsmStatus.notKnown) {
    return tr('This system is not listed in EDSM.');
  }
  final stale = status == EdsmStatus.stale;
  if (status == EdsmStatus.unavailable || (stale && listed == 0)) {
    return tr('Could not check whether EDSM lists this system.');
  }
  if (listed == 0) {
    return tr('EDSM has no body scans for this system yet.');
  }
  final count = formatNumber(listed);
  if (stale) {
    return tr('EDSM bodies loaded from cache: {count}', {'count': count});
  }
  if (total != null && listed < total) {
    return tr('EDSM only lists {known} of {total} bodies for this system.', {
      'known': count,
      'total': formatNumber(total),
    });
  }
  if (countsOnly && total != null) {
    return tr('EDSM lists {known} of {total} bodies for this system.', {
      'known': count,
      'total': formatNumber(total),
    });
  }
  if (!countsOnly && (known > listed || (total != null && total < listed))) {
    return tr('EDSM body data incomplete ({count} loaded)', {'count': count});
  }
  if (total == listed) {
    return tr('EDSM body list complete ({count} loaded)', {'count': count});
  }
  return tr('EDSM bodies loaded: {count}', {'count': count});
}
