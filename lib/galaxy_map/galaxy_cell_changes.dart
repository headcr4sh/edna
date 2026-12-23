import 'dart:async';

/// Committed changes to the systems, scans and visits of a galaxy store.
final class GalaxyCellChanges {
  /// The server forwards only its own database writes.
  static final local = GalaxyCellChanges();

  /// Notifications from the server followed by this client.
  static final remote = GalaxyCellChanges();

  final _events = StreamController<Set<int>>.broadcast();
  final _visits = StreamController<void>.broadcast();
  final _scans = StreamController<Set<int>>.broadcast();
  final _edsm = StreamController<String>.broadcast();
  int _revision = 0;

  Stream<Set<int>> get stream => _events.stream;
  bool get hasCellListeners => _events.hasListener;
  Stream<void> get visits => _visits.stream;
  Stream<Set<int>> get scans => _scans.stream;
  Stream<String> get edsmChanges => _edsm.stream;

  /// Lets a cached sample of the entire galaxy detect committed changes.
  int get revision => _revision;

  void publish(final Iterable<int> cells) {
    if (cells.isEmpty) return;
    _revision++;
    if (_events.hasListener) _events.add(Set.unmodifiable(cells));
  }

  void publishVisits() => _visits.add(null);

  void publishEdsmChange(String system) => _edsm.add(system.toLowerCase());

  void publishScans(final Set<int> addresses) {
    if (addresses.isNotEmpty && _scans.hasListener) {
      _scans.add(Set.unmodifiable(addresses));
    }
  }
}
