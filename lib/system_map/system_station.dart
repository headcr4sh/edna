import 'package:edna/colonisation/facility_data.dart';

String economyKey(String journalKey) {
  final raw = journalKey
      .replaceFirst(r'$economy_', '')
      .replaceFirst(RegExp(r';$'), '')
      .toLowerCase();
  return switch (raw) {
    'agri' => 'agriculture',
    'high tech' => 'hightech',
    _ => raw,
  };
}

typedef LinkTie = ({
  List<SystemStation> rivals,
  SystemStation? receiver,
  bool automatic,
});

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

/// Permanent infrastructure identified by a journal market.
final class SystemStation {
  SystemStation.fromJson(
    Map<String, dynamic> data, {
    this.planId,
    this.projected = false,
  }) : name = data['name'] as String,
       marketId = planId == null ? data['market_id'] as int : -planId,
       stationType = data['station_type'] as String?,
       parentId = data['parent_body_id'] as int?,
       parentName = data['parent_name'] as String?,
       parentSource = data['parent_source'] as String?,
       _data = data;

  // Older servers can still include name-only discoveries.
  static SystemStation? tryFromJson(Object? row) {
    if (row case {
      'name': String _,
      'market_id': final int market,
    } when market > 0) {
      return SystemStation.fromJson(Map<String, dynamic>.from(row));
    }
    return null;
  }

  final Map<String, dynamic> _data;
  final String name;

  /// Only in the map projection. A negative key lets the existing renderer
  /// address a plan without assigning it a journal market or persisting one.
  final int? planId;
  bool get paused => planId != null && _data['paused'] == true;
  final bool projected;
  final int marketId;
  final int? parentId;
  final String? stationType, parentName, parentSource;
  DateTime? get firstSeen => DateTime.tryParse('${_data['first_seen']}');
  DateTime? get lastSeen => DateTime.tryParse('${_data['last_seen']}');
  int? get stationBodyId => _data['station_body_id'] as int?;
  String? get economy =>
      _data['economy_label'] as String? ?? _data['economy'] as String?;
  num? get distanceLs => _data['distance_ls'] as num?;
  num? get latitude => _data['latitude'] as num?;
  num? get longitude => _data['longitude'] as num?;
  bool get hasCoordinates =>
      (latitude?.abs() ?? double.infinity) <= 90 &&
      (longitude?.abs() ?? double.infinity) <= 180;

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
  String? get secondaryEconomy =>
      secondaryEconomyFrom(economies.map((e) => (e.key, e.share)));

  String? secondaryEconomyFrom(
    Iterable<(String, num)> weights, {
    String? estimatedPrimary,
  }) {
    final primary = _data['economy'] as String? ?? estimatedPrimary;
    return primary == null ? null : leadingEconomy(weights, excluding: primary);
  }

  String? leadingEconomy(Iterable<(String, num)> weights, {String? excluding}) {
    final primaryKey = excluding == null ? null : economyKey(excluding);
    num weight = 0;
    String? winner;
    for (final (name, share) in weights) {
      final key = economyKey(name);
      if (key == primaryKey || share < weight) continue;
      winner = share == weight ? null : key;
      weight = share;
    }
    if (winner == null) return null;
    for (final item in economies) {
      if (economyKey(item.key) == winner) return item.name;
    }
    return winner == 'hightech' ? 'High Tech' : winner;
  }

  bool get surface {
    final type = facilityType(resolvedType);
    if (facilityLayouts.containsKey(type)) return isSurfaceFacility(type);
    return _data['surface'] == 1 ||
        latitude != null ||
        parentSource == 'ApproachSettlement';
  }

  // Newly built orbital ports can also report this generic type.
  String? get resolvedType =>
      stationType == null || stationType == 'SurfaceStation'
      ? _data['planned_type'] as String?
      : stationType;

  bool get primaryPort => _data['primary_port'] == 1;
  bool get linkReceiver => _data['link_receiver'] == 1;

  /// Surface and orbital ports compete separately for local strong links.
  /// Within a tie at the highest tier the primary port was built first.
  /// The editor can preview a change of parent or primary designation.
  LinkTie? linkTie(
    Iterable<SystemStation> stations,
    int? parent, {
    bool? primary,
  }) {
    final tier = portTier(resolvedType);
    if (parent == null || tier == null) return null;
    final planetary = isSurfaceFacility(resolvedType);
    final rivals = <SystemStation>[];
    for (final other in stations) {
      if (other.marketId == marketId ||
          other.parentId != parent ||
          isSurfaceFacility(other.resolvedType) != planetary) {
        continue;
      }
      final otherTier = portTier(other.resolvedType);
      if (otherTier == null) continue;
      if (otherTier > tier) return null;
      if (otherTier == tier) rivals.add(other);
    }
    if (rivals.isEmpty) return null;
    final first = (primary ?? primaryPort)
        ? this
        : rivals.where((s) => s.primaryPort).firstOrNull;
    return (
      rivals: rivals,
      receiver:
          first ??
          (linkReceiver && parent == parentId
              ? this
              : rivals.where((s) => s.linkReceiver).firstOrNull),
      automatic: first != null,
    );
  }

  bool receivesLinks(Iterable<SystemStation> stations) =>
      (primaryPort || linkReceiver) &&
      linkTie(stations, parentId)?.receiver == this;

  // An initial, provisional station type may be corrected by a later scan.
  bool get _planMatches =>
      _data['planned_type'] == null ||
      facilityType(_data['planned_type'] as String?) ==
          facilityType(resolvedType);
  String? get subtype => _planMatches ? _data['subtype'] as String? : null;
  String? get layout => _planMatches ? _data['layout'] as String? : null;
  bool get port => canBePrimary(resolvedType);

  StationGroup get group => switch (resolvedType) {
    'CraterPort' || 'CraterOutpost' => StationGroup.ports,
    'OnFootSettlement' => StationGroup.settlements,
    'Hub' => StationGroup.surface,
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
