import 'dart:ui' show VoidCallback;

import 'package:edna/network/state_sections.dart' show StateSection;

/// What a [SessionPart] needs of the session it belongs to.
abstract interface class SessionHost {
  /// Whether the state is not known yet: the journal is still caught up on.
  bool get isLoading;

  /// Whether a commander is playing, including after the initial replay.
  bool get hasActiveCommander;

  /// Does [set] right away, or once the journal is read up to its end: then
  /// only the last [set] of the same [key] counts.
  void publish(Object key, VoidCallback set);

  /// Tells the pages and clients that something changed.
  void notifyListeners();
}

/// A subject of the session - the bookmarks, the feed - which looks after its
/// own state: from the journal where that is read, from the server on clients.
abstract class SessionPart {
  SessionPart(this.host);

  final SessionHost host;

  /// What the server sends its clients of it.
  Iterable<StateSection> get sections;

  /// Forgets what the journal told, before another one is read.
  void clear() {}

  /// What the journal made of it, if it is not in `galaxy.db`: to go on from
  /// after a restart with [resume], see `SessionCheckpoints`.
  Object? toCheckpoint() => null;
  void resume(final Object? json) {}

  /// Lets go of timers and files.
  void dispose() {}
}
