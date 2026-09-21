import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:edna/player_journal/player_journal.dart';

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

  void _onEvent(PlayerJournalEventRecord event) {
    // Shutdown event indicates session end; disable controls & reset session
    if (event is PlayerJournalShutdownEventRecord) {
      _isGameRunning = false;
      _isLoading = false;
      notifyListeners();
      return;
    }

    _isGameRunning = true;

    bool updated = false;

    if (event is PlayerJournalCommanderEventRecord) {
      commander = event;
      updated = true;
    } else if (event is PlayerJournalStatisticsEventRecord) {
      statistics = event;
      updated = true;
    } else if (event is PlayerJournalProgressEventRecord) {
      progress = event;
      updated = true;
    } else if (event is PlayerJournalRankEventRecord) {
      rank = event;
      updated = true;
    } else if (event is PlayerJournalBackpackMaterialsEventRecord) {
      materials = event;
      updated = true;
    } else if (event is PlayerJournalLocationEventRecord) {
      location = event;
      updated = true;
    } else if (event is PlayerJournalDockedEventRecord) {
      docked = event;
      updated = true;
    } else if (event is PlayerJournalFSDJumpEventRecord) {
      fsdJump = event;
      updated = true;
    }

    if (_isLoading && (commander != null || rank != null || progress != null || statistics != null || materials != null || location != null || fsdJump != null)) {
      _isLoading = false;
      updated = true;
    }

    if (updated) {
      notifyListeners();
    }
  }

  void clear() {
    commander = null;
    statistics = null;
    progress = null;
    rank = null;
    materials = null;
    location = null;
    docked = null;
    fsdJump = null;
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
