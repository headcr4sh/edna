import 'dart:async';

/// Committed changes to the positioned systems and visits of a galaxy store.
final class GalaxyCellChanges {
  /// The server forwards only its own database writes.
  static final local = GalaxyCellChanges();

  /// Notifications from the server followed by this client.
  static final remote = GalaxyCellChanges();

  final _events = StreamController<Set<int>>.broadcast();
  final _visits = StreamController<void>.broadcast();
  int _revision = 0;

  Stream<Set<int>> get stream => _events.stream;
  Stream<void> get visits => _visits.stream;

  /// Lets a cached sample of the entire galaxy detect committed changes.
  int get revision => _revision;

  void publish(final Set<int> cells) {
    if (cells.isEmpty) return;
    _revision++;
    if (_events.hasListener) _events.add(Set.unmodifiable(cells));
  }

  void publishVisits() => _visits.add(null);
}
