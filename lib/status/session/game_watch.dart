import 'dart:async' show Timer, unawaited;

import 'package:edna/player_journal/game_process.dart'
    show isGameProcessRunning;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:flutter/foundation.dart';

/// Notices that the game is gone. One which crashed or was killed writes no
/// `Shutdown`: its log just ends. While the journal says the game runs, this
/// looks every [interval] whether it really does.
class GameWatch {
  GameWatch({required this._isWatched, required this._onGone});

  /// Whether the journal says that the game runs.
  final bool Function() _isWatched;
  final VoidCallback _onGone;

  Timer? _timer;
  bool _checking = false;

  /// Whether the game process runs, see `isGameProcessRunning`; replaced by
  /// tests.
  @visibleForTesting
  static Future<bool?> Function() processCheck = isGameProcessRunning;

  /// Whether the status file of the game is old for the crash check: a minute
  /// is enough here - shorter than `Status.staleAfter` - because the process
  /// being gone is checked too, and a frozen game still has its process.
  /// Replaced by tests.
  @visibleForTesting
  static bool Function() statusStale = () =>
      !PlayerJournal().hasLocalStatus ||
      PlayerJournal().status.age > const Duration(minutes: 1);

  @visibleForTesting
  static Duration interval = const Duration(seconds: 15);

  void start() =>
      _timer ??= Timer.periodic(interval, (_) => unawaited(check()));

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// The game is gone if its process does not run and its status file is old.
  /// Both, so that neither a journal read from another machine (no process
  /// here) nor a game idling in a station (no new status) is taken for gone.
  Future<void> check() async {
    if (_checking || !_isWatched()) return;
    _checking = true;
    try {
      final running = await processCheck();
      if (running == false && statusStale() && _isWatched()) {
        debugPrint('E.D.N.A.: the game is gone without Shutdown.');
        _onGone();
      }
    } finally {
      _checking = false;
    }
  }
}
