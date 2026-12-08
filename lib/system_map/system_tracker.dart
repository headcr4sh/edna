import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;
import 'package:edna/system_map/system_body.dart';

/// What the player journal says about the bodies of the system the player is in:
/// `Location`, `FSDJump` and `CarrierJump` say which system that is, `Scan` and
/// `ScanBaryCentre` describe a body, `FSSDiscoveryScan` how many there are and
/// `FSSAllBodiesFound` that all were scanned.
///
/// The journal is replayed from its start, so a jump to another system
/// forgets what was collected for the system before.
class SystemTracker {
  String? _name;
  int? _address;
  int? _bodyCount;
  bool _allBodiesFound = false;
  final Map<String, SystemBody> _bodies = {};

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
        final count = (json['BodyCount'] is int
            ? json['BodyCount'] as int
            : null);
        if (count == null || count == _bodyCount) return false;
        _bodyCount = count;
        return true;
      case 'FSSAllBodiesFound':
        if (_allBodiesFound) return false;
        _allBodiesFound = true;
        return true;
      case 'Scan' || 'ScanBaryCentre':
        final scanned = {
          ...json,
          // A scan of a system which is not the current one (the journal
          // names it) is not part of the map.
        };
        final system = (json['StarSystem'] is String
            ? json['StarSystem'] as String
            : null);
        if (system != null && _name != null && system != _name) return false;
        final body = SystemBody.fromScan(scanned);
        if (body == null) return false;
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

  /// The tracked state as a system map without EDSM, `null` if the system is
  /// not known.
  SystemMap? toMap() => _name == null
      ? null
      : SystemMap(
          name: _name!,
          address: _address,
          bodyCount: _bodyCount,
          allBodiesFound: _allBodiesFound,
          bodies: SystemMap.mergeBodies(const [], _bodies.values),
        );

  void clear() {
    _name = null;
    _address = null;
    _bodyCount = null;
    _allBodiesFound = false;
    _bodies.clear();
  }
}
