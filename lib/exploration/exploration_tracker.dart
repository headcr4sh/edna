import 'package:edna/player_state/state_table.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/scan_events.dart';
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
    this.since,
  });

  /// Estimated credits of the scans and mappings not sold yet.
  final int unsoldScans;
  final int unsoldBodies;
  final int unsoldMapped;
  final OrganicProgress? organic;

  /// Species analysed and not sold yet.
  final int unsoldOrganisms;

  /// When the counting began, if there may have been unsold data before: the
  /// journals of that time are missing. `null` if nothing is.
  final DateTime? since;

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
    'since': ?since?.toIso8601String(),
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
      since: DateTime.tryParse('${j['since']}'),
    );
  }
}

/// A body whose data is not sold yet: about what the scan and mapping it are
/// worth. Without [mapped] it was only scanned.
typedef _Unsold = ({int scan, int? mapping, int? mapped});

/// Exploration data not sold yet: `Scan` events (value of discovery scans),
/// `SAAScanComplete` (mapping, with the efficiency target), `ScanOrganic`
/// (log, sample, analyse); `SellExplorationData`, `MultiSellExplorationData`,
/// `SellOrganicData` and `Died` empty the respective pile.
class ExplorationTracker {
  static const tables = [
    StateTable(
      'commander_exploration',
      {
        'system': 'system TEXT',
        'organic.genus': 'genus TEXT',
        'organic.species': 'species TEXT',
        'organic.body': 'body TEXT',
        'organic.samples': 'samples INTEGER',
        'organisms': 'unsold_organisms INTEGER',
        'complete': 'complete BOOLEAN',
      },
      children: [
        StateTable(
          'commander_unsold_body',
          {
            '#': 'body TEXT',
            'scan': 'scan_value INTEGER',
            'mapping': 'mapping_value INTEGER',
            'mapped': 'mapped_value INTEGER',
          },
          at: 'bodies',
          index: 'position',
        ),
      ],
    ),
  ];

  static const events = {
    'NewCommander',
    'Location',
    'FSDJump',
    'CarrierJump',
    'Scan',
    'SAAScanComplete',
    'SellExplorationData',
    'MultiSellExplorationData',
    'Died',
    'ScanOrganic',
    'SellOrganicData',
  };

  final Map<String, _Unsold> _bodies = {};
  OrganicProgress? _organic;
  int _organisms = 0;
  String? _system;

  /// Whether nothing unsold can be missing: the data was sold or lost, or the
  /// commander is new, since the journals begin.
  bool _complete = false;

  ExplorationState get state => stateSince(null);

  /// The state, counted since [first] unless nothing can be missing.
  ExplorationState stateSince(final DateTime? first) {
    var credits = 0;
    var mapped = 0;
    for (final body in _bodies.values) {
      credits += body.scan + (body.mapped ?? 0);
      if (body.mapped != null) mapped++;
    }
    return ExplorationState(
      unsoldScans: credits,
      unsoldBodies: _bodies.length,
      unsoldMapped: mapped,
      organic: _organic,
      unsoldOrganisms: _organisms,
      since: _complete ? null : first,
    );
  }

  Map<String, Object?> toJson() => {
    'system': ?_system,
    'organic': ?_organic?.toJson(),
    'organisms': _organisms,
    'complete': _complete,
    'bodies': {
      for (final MapEntry(:key, value: b) in _bodies.entries)
        key: {'scan': b.scan, 'mapping': ?b.mapping, 'mapped': ?b.mapped},
    },
  };

  void restore(final Object? json) {
    clear();
    if (json is! Map) return;
    _system = _s(json['system']);
    _organic = OrganicProgress.tryFromJson(json['organic']);
    _organisms = json['organisms'] as int? ?? 0;
    _complete = json['complete'] == true;
    if (json['bodies'] case final Map<Object?, Object?> bodies) {
      for (final MapEntry(:key, :value) in bodies.entries) {
        if (value case {'scan': final int scan}) {
          _bodies['$key'] = (
            scan: scan,
            mapping: value['mapping'] as int?,
            mapped: value['mapped'] as int?,
          );
        }
      }
    }
  }

  void clear() {
    _bodies.clear();
    _organic = null;
    _organisms = 0;
    _system = null;
    _complete = false;
  }

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;

  String _key(final Map<String, dynamic> json) =>
      '${json['SystemAddress'] ?? _system}:${json['BodyID'] ?? json['BodyName']}';

  /// Returns whether the state changed.
  bool apply(final Map<String, dynamic> json) {
    switch (json['event']) {
      case 'NewCommander':
        clear();
        _complete = true;
        return true;
      case 'Location' || 'FSDJump' || 'CarrierJump':
        _system = _s(json['StarSystem']) ?? _system;
        final sampling = _organic != null;
        _organic = null;
        return sampling;
      case 'Scan':
        if (isBeaconScan(json)) return false;
        final body = SystemBody.fromScan(json);
        if (body == null || body.kind == BodyKind.barycentre) return false;
        final value = estimateScanValue(
          body,
          firstDiscovered: json['WasDiscovered'] == false,
        );
        if (value == null) return false;
        final key = _key(json);
        final before = _bodies[key];
        final now = (
          scan: value,
          mapping: estimateMappingValue(
            body,
            efficient: false,
            firstMapped: body.wasMapped == false,
          ),
          mapped: before?.mapped,
        );
        _bodies[key] = now;
        return now != before;
      case 'SAAScanComplete':
        final key = _key(json);
        final body = _bodies[key];
        final value = body?.mapping;
        if (body == null || value == null) return false;
        final mapped = mappingEfficiency(json) ?? true
            ? (value * efficientMapping).round()
            : value;
        _bodies[key] = (scan: body.scan, mapping: value, mapped: mapped);
        return mapped != body.mapped;
      case 'SellExplorationData' || 'MultiSellExplorationData':
        _bodies.clear();
        _complete = true;
        return true;
      case 'Died':
        _bodies.clear();
        _organic = null;
        _organisms = 0;
        _complete = true;
        return true;
      case 'ScanOrganic':
        final samples = switch (json['ScanType']) {
          'Log' => 1,
          'Sample' => 2,
          'Analyse' => 3,
          _ => 0,
        };
        if (samples == 0) return false;
        if (samples == 3) {
          _organisms++;
          _organic = null;
        } else {
          _organic = OrganicProgress(
            genus:
                _s(json['Genus_Localised']) ?? _s(json['Genus']) ?? 'Organism',
            species: _s(json['Species_Localised']) ?? _s(json['Species']),
            body: json['Body']?.toString(),
            samples: samples,
          );
        }
        return true;
      case 'SellOrganicData':
        final any = _organisms > 0;
        _organisms = 0;
        return any;
    }
    return false;
  }
}
