import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;
import 'package:edna/system_map/scan_events.dart';
import 'package:edna/system_map/system_body.dart';

/// What the player journal says about the bodies of the system the player is in:
/// `Location`, `FSDJump` and `CarrierJump` say which system that is, `Scan` and
/// `ScanBaryCentre` describe a body. The honk and `FSSAllBodiesFound` report
/// the system's body count and whether all bodies are known. Mapping updates rings.
///
/// A jump to another system forgets the previous system's bodies. Ring mappings survive a revisit.
class SystemTracker {
  String? _name;
  int? _address;
  BodyReference? _approachedBody;
  int? _bodyCount;
  bool _allBodiesFound = false;
  final Map<String, SystemBody> _bodies = {};
  final _observedRings = <(Object, String), Map<String, BodyRing>>{};
  final _belts = BeltScans();

  /// The name of the current system, `null` while no event told.
  String? get systemName => _name;
  int? get systemAddress => _address;
  int? get bodyCount => _bodyCount;
  bool get allBodiesFound => _allBodiesFound;

  /// The bodies the journal described, in the order they were scanned.
  List<SystemBody> get bodies => List.unmodifiable(_bodies.values);

  /// The player is in the system [name] with this [address]; returns whether
  /// that is another one.
  bool enter(final String name, final int? address) {
    if (name == _name && (address == null || address == _address)) return false;
    _name = name;
    _address = address;
    _bodyCount = null;
    _allBodiesFound = false;
    _bodies.clear();
    _belts.clear();
    return true;
  }

  /// Takes [event] into account; returns whether anything the system map shows
  /// changed.
  bool apply(final PlayerJournalEventRecord event) {
    final json = event.rawJson;
    switch (event.event) {
      case 'Location' || 'FSDJump' || 'CarrierJump':
        final name = (json['StarSystem'] is String
            ? json['StarSystem'] as String
            : null);
        final address = (json['SystemAddress'] is int
            ? json['SystemAddress'] as int
            : null);
        if (name == null) return false;
        final hadApproach = _approachedBody != null;
        _approachedBody = null;
        return enter(name, address) || hadApproach;
      case 'FSSDiscoveryScan' || 'FSSAllBodiesFound':
        if (!_inSystem(json)) return false;
        final finished = event.event == 'FSSAllBodiesFound';
        final reportedCount = json[finished ? 'Count' : 'BodyCount'];
        final count = reportedCount is int && (!finished || _bodyCount == null)
            ? reportedCount
            : _bodyCount;
        final allFound = _allBodiesFound || finished || json['Progress'] == 1;
        if (count == _bodyCount && allFound == _allBodiesFound) return false;
        _bodyCount = count;
        _allBodiesFound = allFound;
        return true;
      case 'SAAScanComplete' || 'SAASignalsFound':
        return _observeRing(json, true);
      case 'ApproachBody':
        if (_name == null || !_inSystem(json)) return false;
        final id = event.integer('BodyID');
        final name = event.string('Body');
        if (id == null && name == null) return false;
        final next = (id: id, name: name);
        if (_approachedBody == next) return false;
        _approachedBody = next;
        return true;
      case 'LeaveBody':
        if (_approachedBody == null || !_inSystem(json)) return false;
        _approachedBody = null;
        return true;
      case 'Scan' || 'ScanBaryCentre':
        if (!_inSystem(json)) return false;
        final name = event.string('BodyName');
        if (isBeltCluster(name)) {
          final parents = BodyParent.listFrom(json['Parents']);
          return parents.firstOrNull?.type == 'Ring' &&
              _belts.observe(
                parents.elementAtOrNull(1),
                event.integer('BodyID'),
                name,
                json['DistanceFromArrivalLS'],
              );
        }
        final body = SystemBody.fromScan(
          json,
          scannedByPlayer: !isBeaconScan(json),
        );
        if (body == null) {
          final mapped = json['WasMapped'];
          return _observeRing(json, mapped is bool ? mapped : null);
        }
        final key = body.id != null ? '#${body.id}' : body.name;
        // A body scanned again - detailed surface scan after the discovery scan -
        // adds to what the first scan told.
        final existing = _bodies[key];
        _bodies[key] = existing == null ? body : existing.merge(body);
        return true;
      default:
        return false;
    }
  }

  bool _inSystem(final Map<String, dynamic> json) =>
      (json['StarSystem'] == null ||
          _name == null ||
          json['StarSystem'] == _name) &&
      (json['SystemAddress'] == null ||
          _address == null ||
          json['SystemAddress'] == _address);

  bool _observeRing(final Map<String, dynamic> json, final bool? mapped) {
    if (_name == null || !_inSystem(json)) return false;
    final name = json['BodyName'];
    if (name is! String) return false;
    final owner = ringOwnerName(name);
    if (owner == null) return false;
    final rings = _observedRings.putIfAbsent((
      _address ?? _name!,
      owner.toLowerCase(),
    ), () => {});
    final key = name.toLowerCase();
    final previous = rings[key];
    if (previous != null &&
        (mapped == null ||
            previous.mapped == mapped ||
            previous.mapped == true)) {
      return false;
    }
    rings[key] = BodyRing(name: name, mapped: mapped);
    return true;
  }

  /// The current journal data augmented by the available EDSM bodies.
  SystemMap? toMap({
    final SystemMap? stored,
    final bool loadingScans = false,
    final Iterable<SystemBody> edsmBodies = const [],
    final int? edsmBodyCount,
    final EdsmStatus edsm = EdsmStatus.unknown,
  }) {
    final name = _name;
    if (name == null) return null;
    SystemBody withObservations(SystemBody source) {
      final body = _belts.attach(source);
      final rings = _observedRings[(_address ?? name, body.name.toLowerCase())];
      return rings == null ? body : body.withRings(rings.values);
    }

    final journal = SystemMap.mergeBodies(
      stored?.bodies ?? const [],
      _bodies.values,
    );
    return SystemMap(
      name: name,
      address: _address,
      approachedBody: _approachedBody,
      reserveLevel: stored?.reserveLevel,
      stations: stored?.stations ?? const [],
      loadingScans: loadingScans,
      bodyCount: _bodyCount ?? stored?.bodyCount,
      allBodiesFound: _allBodiesFound || stored?.allBodiesFound == true,
      bodies: journal.map(withObservations).toList(),
    ).withEdsm(edsmBodies.map(withObservations).toList(), edsmBodyCount, edsm);
  }

  Map<String, Object?> toJson() => {
    'name': ?_name,
    'address': ?_address,
    if (_approachedBody case final body?)
      'approached': {'id': ?body.id, 'name': ?body.name},
    'bodyCount': ?_bodyCount,
    'allFound': _allBodiesFound,
    'bodies': {for (final e in _bodies.entries) e.key: e.value.toJson()},
    'rings': [
      for (final MapEntry(key: (system, owner), value: rings)
          in _observedRings.entries)
        {
          'system': system,
          'owner': owner,
          'rings': [for (final r in rings.values) r.toJson()],
        },
    ],
    'belts': _belts.toJson(),
  };

  void restore(final Object? json) {
    clear();
    final saved = json! as Map;
    _name = saved['name'] as String?;
    _address = saved['address'] as int?;
    if (saved['approached'] case final Map<Object?, Object?> body) {
      _approachedBody = (id: body['id'] as int?, name: body['name'] as String?);
    }
    _bodyCount = saved['bodyCount'] as int?;
    _allBodiesFound = saved['allFound'] == true;
    for (final e in (saved['bodies'] as Map).entries) {
      _bodies['${e.key}'] = SystemBody.tryFromJson(e.value)!;
    }
    for (final o in (saved['rings'] as List).cast<Map<Object?, Object?>>()) {
      _observedRings[(o['system']!, o['owner']! as String)] = {
        for (final ring
            in (o['rings']! as List).map(BodyRing.tryFromJson).nonNulls)
          ring.name.toLowerCase(): ring,
      };
    }
    _belts.restore(saved['belts']);
  }

  void clear() {
    _name = null;
    _address = null;
    _approachedBody = null;
    _bodyCount = null;
    _allBodiesFound = false;
    _bodies.clear();
    _belts.clear();
    _observedRings.clear();
  }
}
