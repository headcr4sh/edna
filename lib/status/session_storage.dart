import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/player_journal/player_journal.dart';

/// The state of the current game session, as the user interface shows it.
///
/// Where the instance runs the game - or reads its journal - the state is
/// folded from the journal events, see [listenTo]. Client instances do not read
/// events: they take over the state of their server, see [applyServerState].
class SessionStorage with ChangeNotifier {
  static final SessionStorage _instance = SessionStorage._internal();

  factory SessionStorage() => _instance;

  PlayerJournalCommanderEventRecord? commander;
  PlayerJournalStatisticsEventRecord? statistics;
  PlayerJournalProgressEventRecord? progress;
  PlayerJournalRankEventRecord? rank;
  PlayerJournalBackpackMaterialsEventRecord? materials;
  PlayerJournalLocationEventRecord? location;
  PlayerJournalDockedEventRecord? docked;
  PlayerJournalFSDJumpEventRecord? fsdJump;
  StreamSubscription<PlayerJournalEventRecord>? _subscription;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _isGameRunning = true;
  bool get isGameRunning => _isGameRunning;

  SessionStorage._internal();

  /// The records which make up the state of the session, i.e. what
  /// [GameStateMessage]s carry to clients.
  Iterable<PlayerJournalEventRecord> get stateRecords =>
      <PlayerJournalEventRecord?>[
        commander,
        statistics,
        progress,
        rank,
        materials,
        location,
        docked,
        fsdJump,
      ].whereType<PlayerJournalEventRecord>();

  /// Folds the events of [source] into the state of the session.
  void listenTo(PlayerJournalEventRecordSource source) {
    _subscription?.cancel();
    _isLoading = true;
    _isGameRunning = true;
    notifyListeners();

    _subscription = source.stream().listen(_onEvent, onError: (error) {
      debugPrint('Error in SessionStorage stream: $error');
      _isLoading = false;
      notifyListeners();
    }, onDone: () {
      _isLoading = false;
      _isGameRunning = false;
      notifyListeners();
    });

    // Dismiss spinner after a short delay if no events or after initial catch-up burst
    Timer(const Duration(seconds: 2), () {
      if (_isLoading) {
        _isLoading = false;
        notifyListeners();
      }
    });
  }

  /// Takes over the state of the session from the server [state] describes,
  /// replacing whatever was known before; `null` while the server cannot be
  /// reached, which leaves no session known at all.
  void applyServerState(GameStateMessage? state) {
    _subscription?.cancel();
    _subscription = null;
    if (state == null) {
      clear();
      return;
    }
    _clearRecords();
    for (final document in state.journal.values) {
      _store(PlayerJournalEventRecord.fromJson(document));
    }
    _isLoading = state.loading;
    _isGameRunning = state.running;
    notifyListeners();
  }

  void _onEvent(PlayerJournalEventRecord event) {
    // Shutdown event indicates session end; disable controls & reset session
    if (event is PlayerJournalShutdownEventRecord) {
      _isGameRunning = false;
      _isLoading = false;
      notifyListeners();
      return;
    }

    _isGameRunning = true;

    final updated = _store(event);

    if (_isLoading && (commander != null || rank != null || progress != null || statistics != null || materials != null || location != null || fsdJump != null)) {
      _isLoading = false;
      notifyListeners();
      return;
    }

    if (updated) {
      notifyListeners();
    }
  }

  /// Keeps [event] if it is part of the session state, returns whether it was.
  bool _store(final PlayerJournalEventRecord event) {
    if (event is PlayerJournalCommanderEventRecord) {
      commander = event;
    } else if (event is PlayerJournalStatisticsEventRecord) {
      statistics = event;
    } else if (event is PlayerJournalProgressEventRecord) {
      progress = event;
    } else if (event is PlayerJournalRankEventRecord) {
      rank = event;
    } else if (event is PlayerJournalBackpackMaterialsEventRecord) {
      materials = event;
    } else if (event is PlayerJournalLocationEventRecord) {
      location = event;
    } else if (event is PlayerJournalDockedEventRecord) {
      docked = event;
    } else if (event is PlayerJournalFSDJumpEventRecord) {
      fsdJump = event;
    } else {
      return false;
    }
    return true;
  }

  void _clearRecords() {
    commander = null;
    statistics = null;
    progress = null;
    rank = null;
    materials = null;
    location = null;
    docked = null;
    fsdJump = null;
  }

  void clear() {
    _clearRecords();
    _isLoading = false;
    _isGameRunning = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
