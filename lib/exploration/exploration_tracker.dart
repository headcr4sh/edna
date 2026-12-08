import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_body.dart';

/// How far apart the samples of a genus must be taken, in metres.
const Map<String, int> organicMinDistance = {
  'aleoida': 150,
  'amphora': 100,
  'anemone': 100,
  'bacterium': 500,
  'bark': 100,
  'brain': 100,
  'cactoida': 300,
  'clypeus': 150,
  'concha': 150,
  'crystalline': 100,
  'electricae': 1000,
  'fonticulua': 500,
  'frutexa': 150,
  'fumerola': 100,
  'fungoida': 300,
  'osseus': 800,
  'recepta': 150,
  'shrubs': 150,
  'stratum': 500,
  'tubus': 800,
  'tussock': 200,
};

/// The distance for the genus called [name] (any language the journal
/// localises to that starts with the English name), `null` if unknown.
int? minDistanceOf(final String? name) {
  if (name == null) return null;
  final n = name.toLowerCase();
  for (final e in organicMinDistance.entries) {
    if (n.contains(e.key)) return e.value;
  }
  return null;
}

/// The organism the commander is sampling.
class OrganicProgress {
  const OrganicProgress({
    required this.genus,
    this.species,
    this.body,
    this.samples = 0,
  });

  final String genus;
  final String? species;
  final String? body;

  /// 1 after the log, 2 after the first sample, 3 when analysed.
  final int samples;

  int? get minDistance => minDistanceOf(genus);

  Map<String, dynamic> toJson() => {
    'genus': genus,
    'species': ?species,
    'body': ?body,
    'samples': samples,
  };

  static OrganicProgress? tryFromJson(final Object? j) =>
      j is Map && j['genus'] is String
      ? OrganicProgress(
          genus: j['genus'] as String,
          species: j['species'] as String?,
          body: j['body'] as String?,
          samples: (j['samples'] as num?)?.toInt() ?? 0,
        )
      : null;
}

class ExplorationState {
  const ExplorationState({
    this.unsoldScans = 0,
    this.unsoldBodies = 0,
    this.unsoldMapped = 0,
    this.organic,
    this.unsoldOrganisms = 0,
  });

  /// Estimated credits of the scans and mappings not sold yet.
  final int unsoldScans;
  final int unsoldBodies;
  final int unsoldMapped;
  final OrganicProgress? organic;

  /// Species analysed and not sold yet.
  final int unsoldOrganisms;

  bool get isEmpty =>
      unsoldBodies == 0 &&
      unsoldMapped == 0 &&
      organic == null &&
      unsoldOrganisms == 0;

  Map<String, dynamic> toJson() => {
    'scans': unsoldScans,
    'bodies': unsoldBodies,
    'mapped': unsoldMapped,
    'organic': organic?.toJson(),
    'organisms': unsoldOrganisms,
  };

  static ExplorationState tryFromJson(final Object? j) {
    if (j is! Map) return const ExplorationState();
    int i(final String k) => (j[k] as num?)?.toInt() ?? 0;
    return ExplorationState(
      unsoldScans: i('scans'),
      unsoldBodies: i('bodies'),
      unsoldMapped: i('mapped'),
      organic: OrganicProgress.tryFromJson(j['organic']),
      unsoldOrganisms: i('organisms'),
    );
  }
}

/// Exploration data not sold yet: `Scan` events (value of discovery scans),
/// `SAAScanComplete` (mapping, with the efficiency target), `ScanOrganic`
/// (log, sample, analyse); `SellExplorationData`, `MultiSellExplorationData`,
/// `SellOrganicData` and `Died` empty the respective pile.
class ExplorationTracker {
  final Map<String, int> _scans = {};
  final Map<String, int> _mappings = {};
  final Map<String, SystemBody> _seen = {};
  OrganicProgress? _organic;
  int _organisms = 0;
  String? _system;

  ExplorationState get state => ExplorationState(
    unsoldScans:
        _scans.values.fold(0, (a, b) => a + b) +
        _mappings.values.fold(0, (a, b) => a + b),
    unsoldBodies: _scans.length,
    unsoldMapped: _mappings.length,
    organic: _organic,
    unsoldOrganisms: _organisms,
  );

  void clear() {
    _scans.clear();
    _mappings.clear();
    _seen.clear();
    _organic = null;
    _organisms = 0;
    _system = null;
  }

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;

  String _key(final Map<String, dynamic> json) =>
      '${json['SystemAddress'] ?? _system}:${json['BodyID'] ?? json['BodyName']}';

  /// Returns whether the state changed.
  bool apply(final Map<String, dynamic> json) {
    final before = state.toJson().toString();
    switch (json['event']) {
      case 'Location' || 'FSDJump' || 'CarrierJump':
        _system = _s(json['StarSystem']) ?? _system;
        _organic = null;
      case 'Scan':
        if (json['ScanType'] == 'NavBeaconDetail') break;
        final body = SystemBody.fromScan(json);
        if (body == null || body.kind == BodyKind.barycentre) break;
        final key = _key(json);
        _seen[key] = body;
        final value = estimateScanValue(
          body,
          firstDiscovered: json['WasDiscovered'] == false,
        );
        if (value != null) _scans[key] = value;
      case 'SAAScanComplete':
        final key = _key(json);
        final body = _seen[key];
        if (body == null) break;
        final target = json['EfficiencyTarget'];
        final used = json['ProbesUsed'];
        final value = estimateMappingValue(
          body,
          efficient: target is num && used is num ? used <= target : true,
          firstMapped: body.wasMapped == false,
        );
        if (value != null) _mappings[key] = value;
      case 'SellExplorationData' || 'MultiSellExplorationData':
        _scans.clear();
        _mappings.clear();
      case 'Died':
        _scans.clear();
        _mappings.clear();
        _organic = null;
        _organisms = 0;
      case 'ScanOrganic':
        final type = json['ScanType'];
        final genus =
            _s(json['Genus_Localised']) ?? _s(json['Genus']) ?? 'Organism';
        final species = _s(json['Species_Localised']) ?? _s(json['Species']);
        final samples = switch (type) {
          'Log' => 1,
          'Sample' => 2,
          'Analyse' => 3,
          _ => 0,
        };
        if (samples == 0) break;
        if (samples == 3) {
          _organisms++;
          _organic = null;
        } else {
          _organic = OrganicProgress(
            genus: genus,
            species: species,
            body: json['Body']?.toString(),
            samples: samples,
          );
        }
      case 'SellOrganicData':
        _organisms = 0;
    }
    return before != state.toJson().toString();
  }
}
