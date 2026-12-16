import 'package:edna/exploration/honk_model.dart';

/// Keeps the journal inputs for the first honk of the current visit.
/// Use event timestamps so the same window applies to live play and replay.
final class HonkTracker {
  int? _address;
  final _scans = <int, Map<String, dynamic>>{};
  Map<String, dynamic>? _honk;
  DateTime? _cutoff;
  // Journal timestamps only resolve whole seconds. Event order tells us
  // which automatic planet scans already contributed to the honk fraction.
  final _before = <int>{};

  /// Planets and belt clusters can arrive before the first star.
  bool get ready => _honk != null && _scans.values.any(isHonkStar);

  bool clear() {
    final changed = _honk != null;
    _address = null;
    _scans.clear();
    _before.clear();
    _honk = null;
    _cutoff = null;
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
    final at = DateTime.tryParse('${event['timestamp']}');
    if (at == null) return changed;

    if (event['event'] == 'FSSDiscoveryScan') {
      final count = event['BodyCount'];
      if (_honk != null || count is! int || count < 1) return changed;
      _honk = event;
      _cutoff = at.add(honkScanDelay);
      return true;
    }

    if (!isHonkScan(event)) return changed;
    final id = event['BodyID'] as int;
    final cutoff = _cutoff;
    if ((cutoff != null && at.isAfter(cutoff)) || _scans.containsKey(id)) {
      return changed;
    }
    // Keep the arrival star even when the commander waits before honking.
    _scans[id] = event;
    if (_honk == null && event['PlanetClass'] != null) _before.add(id);
    return changed || _honk != null;
  }

  HonkPrediction? predict(HonkModel? model) {
    final honk = _honk;
    if (model == null || honk == null || !ready) return null;
    try {
      return model.predict(
        honk: honk,
        scans: _scans.values,
        planetsBeforeHonk: _before,
      );
    } on FormatException {
      return null;
    } on TypeError {
      // Older or malformed scans can have different field shapes.
      return null;
    }
  }
}
