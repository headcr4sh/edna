import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;
import 'package:edna/system_map/system_body.dart';

/// What the player journal says about the bodies of the system the player is in:
/// `Location`, `FSDJump` and `CarrierJump` say which system that is, `Scan` and
/// `ScanBaryCentre` describe a body, `FSSDiscoveryScan` how many there are and
/// `FSSAllBodiesFound` that all were scanned. Surface mapping events update rings.
///
/// The journal is replayed from its start, so a jump to another system
/// forgets the previous system's bodies. Ring mappings survive a revisit.
class SystemTracker {
  String? _name;
  int? _address;
  int? _bodyCount;
  bool _allBodiesFound = false;
  final Map<String, SystemBody> _bodies = {};
  final _observedRings = <(String, String), Map<String, BodyRing>>{};

  /// The name of the current system, `null` while no event told.
  String? get systemName => _name;
  int? get systemAddress => _address;
  int? get bodyCount => _bodyCount;
  bool get allBodiesFound => _allBodiesFound;

  /// The bodies the journal described, in the order they were scanned.
  List<SystemBody> get bodies => List.unmodifiable(_bodies.values);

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
        final sameSystem =
            address != null && address == _address ||
            (address == null && name == _name);
        if (sameSystem && name == _name) return false;
        _name = name;
        _address = address;
        _bodyCount = null;
        _allBodiesFound = false;
        _bodies.clear();
        return true;
      case 'FSSDiscoveryScan':
        if (!_inSystem(json)) return false;
        final count = (json['BodyCount'] is int
            ? json['BodyCount'] as int
            : null);
        if (count == null || count == _bodyCount) return false;
        _bodyCount = count;
        return true;
      case 'FSSAllBodiesFound':
        if (!_inSystem(json) || _allBodiesFound) return false;
        _allBodiesFound = true;
        if (json['Count'] case final int count) _bodyCount ??= count;
        return true;
      case 'SAAScanComplete' || 'SAASignalsFound':
        return _observeRing(json, true);
      case 'Scan' || 'ScanBaryCentre':
        if (!_inSystem(json)) return false;
        final body = SystemBody.fromScan(json);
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
      _name!,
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
    final Iterable<SystemBody> edsmBodies = const [],
    final int? edsmBodyCount,
    final EdsmStatus edsm = EdsmStatus.unknown,
  }) {
    final name = _name;
    if (name == null) return null;
    return SystemMap(
      name: name,
      address: _address,
      bodyCount: _bodyCount ?? edsmBodyCount,
      allBodiesFound: _allBodiesFound,
      bodies: [
        for (final body in SystemMap.mergeBodies(edsmBodies, _bodies.values))
          if (_observedRings[(name, body.name.toLowerCase())] case final rings?)
            body.merge(
              SystemBody(
                id: body.id,
                name: body.name,
                kind: body.kind,
                rings: rings.values.toList(),
              ),
            )
          else
            body,
      ],
      edsm: edsm,
    );
  }

  void clear() {
    _name = null;
    _address = null;
    _bodyCount = null;
    _allBodiesFound = false;
    _bodies.clear();
    _observedRings.clear();
  }
}
