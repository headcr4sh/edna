/// Listed in display order.
enum StationGroup {
  starports('Starports'),
  outposts('Outposts'),
  orbital('Orbital installations'),
  ports('Planetary ports'),
  settlements('Settlements'),
  surface('Other surface facilities'),
  other('Other stations');

  const StationGroup(this.label);
  final String label;
}

/// Permanent infrastructure reported by the journal. A signal can be the
/// only observation of an installation, even after many visits.
final class SystemStation {
  SystemStation.fromJson(Map<String, dynamic> data)
    : id = data['id'] as int,
      name = data['name'] as String,
      marketId = data['market_id'] as int?,
      stationType = data['station_type'] as String?,
      signalType = data['signal_type'] as String?,
      parentId = data['parent_body_id'] as int?,
      parentName = data['parent_name'] as String?,
      parentSource = data['parent_source'] as String?,
      _data = data;

  final Map<String, dynamic> _data;
  final int id;
  final String name;
  final int? marketId, parentId;
  final String? stationType, signalType, parentName, parentSource;
  DateTime? get firstSeen => DateTime.tryParse('${_data['first_seen']}');
  DateTime? get lastSeen => DateTime.tryParse('${_data['last_seen']}');
  int? get stationBodyId => _data['station_body_id'] as int?;
  String? get economy =>
      _data['economy_label'] as String? ?? _data['economy'] as String?;
  num? get distanceLs => _data['distance_ls'] as num?;
  num? get latitude => _data['latitude'] as num?;
  num? get longitude => _data['longitude'] as num?;
  int? get small => _data['pads_small'] as int?;
  int? get medium => _data['pads_medium'] as int?;
  int? get large => _data['pads_large'] as int?;
  Iterable<String> get services =>
      (_data['services'] as List? ?? const []).whereType<String>();
  Iterable<({String key, String name, num share})> get economies sync* {
    for (final item in _data['economies'] as List? ?? const []) {
      if (item case {
        'Name': final String name,
        'Proportion': final num share,
      }) {
        final localised = item['Name_Localised'];
        yield (
          key: name,
          name: localised is String ? localised : name,
          share: share,
        );
      }
    }
  }

  /// The journal names only the primary economy. Show a second one if
  /// exactly one other economy has the highest remaining positive weight.
  String? get secondaryEconomy {
    final primary = _data['economy'];
    if (primary == null) return null;
    num weight = 0;
    String? secondary;
    for (final item in economies) {
      if (item.key == primary || item.share < weight) continue;
      secondary = item.share == weight ? null : item.name;
      weight = item.share;
    }
    return secondary;
  }

  bool get surface =>
      _data['surface'] == 1 ||
      latitude != null ||
      parentSource == 'ApproachSettlement' ||
      const {
        'OnFootSettlement',
        'CraterPort',
        'CraterOutpost',
      }.contains(stationType);

  /// New orbital stations can still report SurfaceStation when docking.
  /// Use the FSS shape until the journal supplies a specific station type.
  String? get resolvedType {
    if (stationType != null && stationType != 'SurfaceStation') {
      return stationType;
    }
    return switch (signalType) {
      'StationONeilOrbis' || 'StationONeilCylinder' => 'Orbis',
      'StationCoriolis' => 'Coriolis',
      'StationDodec' => 'Dodec',
      'StationAsteroid' => 'AsteroidBase',
      'StationBernalSphere' || 'Outpost' || 'Installation' => signalType,
      _ => null,
    };
  }

  StationGroup get group => switch (resolvedType) {
    'CraterPort' || 'CraterOutpost' => StationGroup.ports,
    'OnFootSettlement' => StationGroup.settlements,
    'Installation' => StationGroup.orbital,
    'Outpost' => StationGroup.outposts,
    'Coriolis' ||
    'Orbis' ||
    'Ocellus' ||
    'Bernal' ||
    'StationBernalSphere' ||
    'Dodec' ||
    'AsteroidBase' => StationGroup.starports,
    _ => surface ? StationGroup.surface : StationGroup.other,
  };

  Map<String, dynamic> toJson() => _data;
}
