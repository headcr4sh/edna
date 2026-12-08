import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'package:flutter/foundation.dart';
import 'package:edna/ed_server_status/ed_server_status.dart' show ServerStatus;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/cargo/cargo_model.dart' show CargoHold, CargoTracker;
import 'package:edna/commander/commander.dart' show Commander, CommanderTracker;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxyMap, JumpLog;
import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/wing/wing_model.dart';
import 'package:edna/system_map/system_body.dart' show SystemMap;
import 'package:edna/theme/hud_colors.dart' show HudColorMatrix, HudColors;
import 'package:edna/system_map/system_tracker.dart';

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

  /// What the journal says about the bodies of the current system, see
  /// [SystemTracker]. Only filled where the journal is read.
  final SystemTracker tracker = SystemTracker();

  /// Notifies when [tracker] changed - the input of `SystemMapService`.
  final ValueNotifier<int> trackerChanges = ValueNotifier<int>(0);

  /// Where the player jumped to, see [JumpLog]. Only filled where the journal
  /// is read.
  final JumpLog jumpLog = JumpLog();

  /// Notifies when [jumpLog] changed - the input of `GalaxyService`.
  final ValueNotifier<int> jumpLogChanges = ValueNotifier<int>(0);

  /// What the journal says about the hold of the ship, see [CargoTracker].
  /// Only filled where the journal is read.
  final CargoTracker cargoTracker = CargoTracker();

  /// Notifies when [cargoTracker] changed - the input of `CargoService`.
  final ValueNotifier<int> cargoChanges = ValueNotifier<int>(0);

  /// The hold of the ship and what its cargo fetches nearby: made by
  /// `CargoService` where the journal is read, taken over from the server on
  /// clients.
  CargoHold? cargo;
  String? _cargoJson;

  void setCargo(final CargoHold? value) {
    final json = value == null ? null : jsonEncode(value.toJson());
    if (json == _cargoJson) return;
    _cargoJson = json;
    cargo = value;
    notifyListeners();
  }

  /// What the journal says about the commander, see [CommanderTracker].
  /// Only filled where the journal is read.
  final CommanderTracker commanderTracker = CommanderTracker();

  /// The commander - ranks, credits, ship, reputation, Powerplay, squadron,
  /// engineers: taken from [commanderTracker], and from the server on clients.
  Commander? cmdr;
  String? _cmdrJson;

  void _setCmdr(final Commander? value) {
    final json = value == null ? null : jsonEncode(value.toJson());
    if (json == _cmdrJson) return;
    _cmdrJson = json;
    cmdr = value;
  }

  /// What the journal says about the wing of the player, see [WingTracker].
  /// Only filled where the journal is read.
  final WingTracker wingTracker = WingTracker();

  /// What the journal says was written in the chat, see [ChatLog].
  final ChatLog chatLog = ChatLog();

  /// The chat of the session, oldest first: from [chatLog], and from the
  /// server on clients.
  List<ChatMessage> chat = const [];
  String? _chatJson;

  void _setChat(final List<ChatMessage> value) {
    final json = jsonEncode([for (final m in value) m.toJson()]);
    if (json == _chatJson) return;
    _chatJson = json;
    chat = value;
  }

  /// The wing the player is in, `null` while in none: taken from
  /// [wingTracker], and from the server on clients.
  Wing? wing;
  String? _wingJson;

  void _setWing(final Wing? value) {
    final json = value == null ? null : jsonEncode(value.toJson());
    if (json == _wingJson) return;
    _wingJson = json;
    wing = value;
  }

  /// Where the player is and has been: made by `GalaxyService` where the
  /// journal is read, taken over from the server on clients.
  GalaxyMap? galaxyMap;
  String? _galaxyMapJson;

  void setGalaxyMap(final GalaxyMap? map) {
    final json = map == null ? null : jsonEncode(map.toJson());
    if (json == _galaxyMapJson) return;
    _galaxyMapJson = json;
    galaxyMap = map;
    notifyListeners();
  }

  /// The system the player is in and its bodies: made by `SystemMapService`
  /// where the journal is read, taken over from the server on clients.
  SystemMap? systemMap;
  String? _systemMapJson;

  /// Sets [systemMap], notifying only if it is not what it was already.
  void setSystemMap(final SystemMap? map) {
    final json = map == null ? null : jsonEncode(map.toJson());
    if (json == _systemMapJson) return;
    _systemMapJson = json;
    systemMap = map;
    notifyListeners();
  }

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  /// The version of the running game as the journal's file header names it,
  /// `null` while the game is not known to run. Announced via mDNS.
  final ValueNotifier<String?> gameVersion = ValueNotifier<String?>(null);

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
    tracker.clear();
    jumpLog.clear();
    cargoTracker.clear();
    commanderTracker.clear();
    _setCmdr(null);
    wingTracker.clear();
    chatLog.clear();
    _setChat(const []);
    _setWing(null);
    _isLoading = true;
    _isGameRunning = true;
    notifyListeners();
    trackerChanges.value++;

    _subscription = source.stream().listen(
      _onEvent,
      onError: (error) {
        debugPrint('Error in SessionStorage stream: $error');
        _isLoading = false;
        notifyListeners();
      },
      onDone: () {
        _isLoading = false;
        _isGameRunning = false;
        gameVersion.value = null;
        notifyListeners();
      },
    );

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
    systemMap = SystemMap.tryFromJson(state.system);
    galaxyMap = GalaxyMap.tryFromJson(state.galaxy);
    cargo = CargoHold.tryFromJson(state.cargo);
    _cargoJson = null;
    _setWing(Wing.tryFromJson(state.wing));
    _setCmdr(Commander.tryFromJson(state.cmdr));
    _setChat(ChatLog.messagesFromJson(state.chat));
    ServerStatus.instance.applyFromServer(state.edServer);
    gameVersion.value = state.gameVersion;
    _galaxyMapJson = null;
    // The colours of the HUD are those of the machine the game runs on.
    HudColors().matrix = HudColorMatrix.tryFromJson(state.hud);
    _systemMapJson = null;
    notifyListeners();
  }

  void _onEvent(PlayerJournalEventRecord event) {
    // Shutdown event indicates session end; disable controls & reset session
    if (event is PlayerJournalShutdownEventRecord) {
      _isGameRunning = false;
      gameVersion.value = null;
      _isLoading = false;
      wingTracker.clear();
      _setWing(null);
      notifyListeners();
      return;
    }

    _isGameRunning = true;
    if (event is PlayerJournalFileheaderEventRecord) {
      gameVersion.value = event.gameVersion;
    }

    if (tracker.apply(event)) {
      trackerChanges.value++;
    }
    if (jumpLog.apply(event)) {
      jumpLogChanges.value++;
    }
    if (cargoTracker.apply(event.rawJson)) {
      cargoChanges.value++;
    }
    var updated = _store(event);
    if (commanderTracker.apply(event.rawJson)) {
      _setCmdr(commanderTracker.commander);
      updated = true;
    }
    final said = chatLog.apply(event);
    if (said != null) {
      _setChat(chatLog.messages);
      updated = true;
      // A commander who writes right now is worth knowing: ask EDSM (servers
      // only, and the answer is kept for an hour) so that the chat shows
      // their ranks at once. Old lines of the journal are not worth asking
      // about.
      final name = said.commander;
      if (name != null &&
          ExternalAccess.allowed &&
          DateTime.now().difference(said.at) < const Duration(minutes: 5)) {
        unawaited(CommanderDirectory().lookup(name));
      }
    }
    if (wingTracker.apply(event)) {
      _setWing(wingTracker.wing);
      updated = true;
    }

    if (_isLoading &&
        (commander != null ||
            rank != null ||
            progress != null ||
            statistics != null ||
            materials != null ||
            location != null ||
            fsdJump != null)) {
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
    tracker.clear();
    jumpLog.clear();
    cargoTracker.clear();
    cargo = null;
    _cargoJson = null;
    commanderTracker.clear();
    _setCmdr(null);
    wingTracker.clear();
    _setWing(null);
    chatLog.clear();
    _setChat(const []);
    ServerStatus.instance.applyFromServer(null);
    gameVersion.value = null;
    galaxyMap = null;
    _galaxyMapJson = null;
    systemMap = null;
    _systemMapJson = null;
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
