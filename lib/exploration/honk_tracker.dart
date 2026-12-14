import 'package:edna/exploration/honk_model.dart';

/// Keeps the journal inputs for the first honk of the current visit.
/// Use event timestamps so the same window applies to live play and replay.
final class HonkTracker {
  int? _address;
  final _stars = <({DateTime at, Map<String, dynamic> scan})>[];
  Map<String, dynamic>? _honk;
  DateTime? _honkAt;

  bool get ready => _honk != null && _stars.isNotEmpty;

  bool clear() {
    final changed = _honk != null;
    _address = null;
    _stars.clear();
    _honk = null;
    _honkAt = null;
    return changed;
  }

  /// Returns whether the prediction inputs changed or were invalidated.
  bool apply(
    Map<String, dynamic> event, {
    required int? address,
    required bool complete,
  }) {
    if (complete) return clear();
    var changed = false;
    if (address != _address) {
      changed = clear();
      _address = address;
    }
    if (address == null || event['SystemAddress'] != address) return changed;
    final eventType = event['event'];
    if (eventType != 'Scan' && eventType != 'FSSDiscoveryScan') return changed;
    final at = DateTime.tryParse('${event['timestamp']}');
    if (at == null) return changed;

    final honk = _honkAt;
    if (eventType == 'FSSDiscoveryScan') {
      final count = event['BodyCount'];
      if (honk != null || count is! int || count < 1) return changed;
      _honk = event;
      _honkAt = at;
      _stars.removeWhere((star) => !_inWindow(star.at, at));
      return true;
    }

    final type = event['StarType'];
    final id = event['BodyID'];
    if (event['ScanType'] != 'AutoScan' ||
        type is! String ||
        type.isEmpty ||
        id is! int) {
      return changed;
    }
    if (honk == null) {
      final oldest = at.subtract(const Duration(seconds: 60));
      _stars.removeWhere((star) => star.at.isBefore(oldest));
    } else if (!_inWindow(at, honk) ||
        _stars.any((star) => star.scan['BodyID'] == id)) {
      return changed;
    }
    _stars.add((at: at, scan: event));
    return changed || honk != null;
  }

  HonkPrediction? predict(HonkModel? model) {
    final honk = _honk;
    if (model == null || honk == null) return null;
    try {
      return model.predict(honk: honk, scans: _stars.map((star) => star.scan));
    } on FormatException {
      return null;
    } on TypeError {
      // Older or malformed scans can have different field shapes.
      return null;
    }
  }

  static bool _inWindow(DateTime at, DateTime honk) =>
      !at.isBefore(honk.subtract(const Duration(seconds: 60))) &&
      !at.isAfter(honk.add(const Duration(seconds: 5)));
}
