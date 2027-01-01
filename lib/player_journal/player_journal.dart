// No library name needed

export './event_record/player_journal_event_record.dart';
export './companion_file.dart';
export './companion_files.dart';
export './journal_event_catalogue.dart';
export './player_journal_event_record_log_widget.dart';
export './player_journal_event_record_source.dart';
export './player_journal_event_type.dart';
export './status.dart';

import 'package:edna/host_environment.dart' show HostEnvironment;
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io';

import 'package:edna/player_journal/steam_journal.dart'
    show findSteamJournal, journalInLibrary;
import 'package:path/path.dart' as path;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/player_journal/json_file.dart' show JsonFile;
import 'package:material_ui/material_ui.dart';
import 'package:logger/logger.dart';

import 'package:edna/network/protocol.dart' show GameStateMessage;
import './status.dart';

final logger = Logger();

class PlayerJournal with ChangeNotifier {
  /// The directory the journal of the player is in, whether it exists yet or
  /// not; `null` where no such directory can be determined.
  static Directory? journalDirectory() {
    // A browser has no files: the web client follows a server.
    if (kIsWeb) return null;
    final String edJournalPath;
    final ednaJournalDirEnv = HostEnvironment.variables()['EDNA_JOURNAL_DIR'];
    final edJournalDirEnv = HostEnvironment.variables()['ED_JOURNAL_DIR'];
    final configOverride = EdnaAppSettings().journalDirOverride;

    if (configOverride != null && configOverride.isNotEmpty) {
      edJournalPath = configOverride;
    } else if (ednaJournalDirEnv != null) {
      edJournalPath = ednaJournalDirEnv;
    } else if (edJournalDirEnv != null) {
      edJournalPath = edJournalDirEnv;
    } else if (Platform.isWindows) {
      final userHomePath = HostEnvironment.variables()['USERPROFILE'];
      if (userHomePath == null || userHomePath.isEmpty) {
        return null;
      }
      edJournalPath = path.join(
        userHomePath,
        'Saved Games',
        'Frontier Developments',
        'Elite Dangerous',
      );
    } else if (Platform.isLinux) {
      final userHomePath = HostEnvironment.variables()['HOME'];
      if (userHomePath == null || userHomePath.isEmpty) {
        return null;
      }
      edJournalPath = linuxJournalPath(userHomePath);
    } else {
      return null;
    }
    return Directory(edJournalPath);
  }

  static ({String home, String path})? _linuxJournal;

  /// The journal directory on Linux: where the Steam configuration below
  /// [home] says the game is installed (see [findSteamJournal]), else the
  /// default library in `~/.local/share/Steam`. Looked up once, at the start.
  static String linuxJournalPath(final String home) {
    final known = _linuxJournal;
    if (known != null && known.home == home) return known.path;
    final found = findSteamJournal(home)?.path;
    final result =
        found ?? journalInLibrary(path.join(home, '.local', 'share', 'Steam'));
    _linuxJournal = (home: home, path: result);
    return result;
  }

  /// The directory of the journal, `null` while it does not exist - e.g.
  /// because the game was never started on this machine.
  static Directory? localJournalPath() {
    final directory = journalDirectory();
    return directory != null && directory.existsSync() ? directory : null;
  }

  static final PlayerJournal _instance = PlayerJournal._internal();

  factory PlayerJournal() => _instance;

  JsonFile<Status>? _status;

  /// Set while this instance mirrors a server, see [followServer].
  bool _followsServer = false;

  /// The state of the game the server last sent, `null` while none is known.
  GameStateMessage? _serverState;

  /// Whether the status file of a local Elite Dangerous installation is read.
  ///
  /// `false` in client mode, where the status of the ship is what the server
  /// says, see [followServer].
  bool get hasLocalStatus => !_followsServer && _status != null;

  Status get status {
    if (_followsServer) {
      return _serverState?.status ?? _unknownStatus;
    }
    return _localStatus;
  }

  Status get _localStatus {
    final sample = _status?.model;
    if (sample == null || identical(sample, _discarded)) return _unknownStatus;
    if (_since case final since? when sample.timestamp.isBefore(since)) {
      return _unknownStatus;
    }
    return sample;
  }

  String? _owner;
  DateTime? _since;
  Status? _discarded;

  /// Status.json has no Frontier ID. A sample already displayed for another
  /// career cannot be reused, even if both events have the same timestamp.
  void selectCommander(
    String? fid, {
    DateTime? since,
    bool newCareer = false,
    bool replayed = false,
  }) {
    if (_followsServer) return;
    final changed = _owner != null && (_owner != fid || newCareer);
    _owner = fid;
    _since = since;
    if (changed ||
        newCareer ||
        fid == null ||
        (since != null &&
            _lastKnownStatus?.timestamp.isBefore(since) == true)) {
      _lastKnownStatus = null;
    }
    // A replay can start with the current game's status already on disk.
    if (changed && !replayed) _discarded = _status?.model;
    if (status.isKnown) _lastKnownStatus = status;
    if (changed) notifyListeners();
  }

  /// The status as the game last wrote it for a commander. In the main menu
  /// and when it ends, the game writes one which says nothing: this is what
  /// was known before, offline. Set by [restoreStatus] after a start.
  Status get lastKnownStatus {
    final now = status;
    return _followsServer || now.isKnown
        ? now
        : _lastKnownStatus?.asOffline ?? now;
  }

  Status? _lastKnownStatus;

  /// Takes the status saved when the game last ran, unless the game told of
  /// a later one.
  void restoreStatus(final Status saved) {
    if (_lastKnownStatus != null || status.isKnown) return;
    _lastKnownStatus = saved;
    notifyListeners();
  }

  void _onLocalStatus() {
    _discarded = null;
    final now = _localStatus;
    if (now.isKnown) _lastKnownStatus = now;
    notifyListeners();
  }

  static final Status _unknownStatus = Status(
    timestamp: DateTime.fromMillisecondsSinceEpoch(0),
    event: 'Status',
    flags: 0,
  );

  /// Shows the ship status [state] says the server has, instead of the local
  /// status file. `null` while the server cannot be reached.
  void followServer(GameStateMessage? state) {
    _followsServer = true;
    _serverState = state;
    notifyListeners();
  }

  /// Reads the status of the ship from the local status file again, see
  /// [followServer].
  void followLocal() {
    if (!_followsServer && _serverState == null) {
      return;
    }
    _followsServer = false;
    _serverState = null;
    notifyListeners();
  }

  PlayerJournal._internal() {
    _attachStatusFile();
    // The game may be started after E.D.N.A. - and so write its status file
    // only later. Until the status file can be watched the status is unknown,
    // and an offline status is judged again periodically.
    Timer.periodic(const Duration(seconds: 5), (timer) {
      final attached = _attachStatusFile();
      if (attached || status.offline) {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  /// Watches the status file of the journal directory, as soon as that
  /// directory exists. Returns whether this call started watching it.
  ///
  /// Follows the journal directory: one configured in the preferences (which
  /// are read only after this instance exists), or changed there later, moves
  /// the watch, see [refreshLocation].
  bool _attachStatusFile() {
    final journalPath = PlayerJournal.journalDirectory();
    final dir = journalPath == null || !journalPath.existsSync()
        ? null
        : journalPath.absolute.path;
    if (_status != null && dir == _statusDir) {
      return false;
    }
    if (_status != null) {
      // The journal moved: what the old directory said is not the status.
      _status!.removeListener(_onLocalStatus);
      _owner = null;
      _since = null;
      _discarded = null;
      _lastKnownStatus = null;
      _status!.close();
      _status = null;
      _statusDir = null;
      notifyListeners();
    }
    if (dir == null) {
      return false;
    }
    _statusDir = dir;
    _status = JsonFile(
      file: File(path.join(dir, 'Status.json')),
      decoder: Status.fromJson,
    );
    _status!.addListener(_onLocalStatus);
    return true;
  }

  /// The directory `Status.json` is read from, `null` while none is.
  String? get statusDirectory => _statusDir;
  String? _statusDir;

  /// Reads the status from the journal directory as it is configured now -
  /// after the preferences were loaded or the directory was changed there.
  void refreshLocation() {
    if (_attachStatusFile()) notifyListeners();
  }
}
