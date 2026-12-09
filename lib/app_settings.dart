import 'package:edna/l10n/dates.dart' show TimeDisplay;
import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/theme/hud_colors.dart' show HudScheme;
import 'package:edna/network/web_client.dart' show generateWebToken;
import 'package:material_ui/material_ui.dart' show ChangeNotifier, Locale;
import 'package:logger/logger.dart' show Logger;
import 'package:shared_preferences/shared_preferences.dart';

final logger = Logger();

const _appLocaleKey = 'app.locale';
const _appModeKey = 'app.mode';
const _appJournalDirOverrideKey = 'app.journalDirOverride';
const _appExpertModeKey = 'app.expertMode';
const _appHudEffectsKey = 'app.hudEffects';
const _appTimeDisplayKey = 'app.timeDisplay';
const _debugLogMaxMegabytesKey = 'debug.logMaxMegabytes';
const _appServerIdKey = 'app.serverId';
const _frontierClientIdKey = 'frontier.clientId';
const _frontierClientSecretKey = 'frontier.clientSecret';
const _frontierRedirectUriKey = 'frontier.redirectUri';
const _frontierSessionKey = 'frontier.session';
const _inaraApiKey = 'inara.apiKey';
const _rescueKeyPrefix = 'rescue.';
const _inaraSendDataKey = 'inara.sendData';
const _inaraSentUntilKey = 'inara.sentUntil';
const _edsmApiKey = 'edsm.apiKey';
const _edsmSendDataKey = 'edsm.sendData';
const _edsmSendDataSinceKey = 'edsm.sendDataSince';
const _edsmQueueKey = 'edsm.journalQueue';
const _eddnSendDataKey = 'eddn.sendData';
const _eddnSendDataSinceKey = 'eddn.sendDataSince';
const _eddnQueueKey = 'eddn.queue';
const _mcpEnabledKey = 'mcp.enabled';
const _hudSchemeKey = 'hud.scheme';
const _hudRememberedKey = 'hud.remembered';
const _mcpTokenKey = 'mcp.token';
const _feedNoToastKey = 'feed.noToast';
const _feedHiddenKey = 'feed.hidden';
const _miningHighlightsKey = 'mining.highlights';
const _materialsSortKey = 'materials.sort';

class EdnaAppSettings with ChangeNotifier {
  static final EdnaAppSettings _instance = EdnaAppSettings._internal();

  factory EdnaAppSettings() => _instance;

  late SharedPreferences _preferences;
  bool _isInitialized = false;

  Future<EdnaAppSettings> initialize({
    final SharedPreferences? preferences,
  }) async {
    if (preferences != null) {
      _preferences = preferences;
    } else {
      _preferences = await SharedPreferences.getInstance();
    }
    _isInitialized = true;
    notifyListeners();
    return this;
  }

  EdnaAppMode get mode {
    final mode = _isInitialized
        ? EdnaAppMode.fromString(_preferences.getString(_appModeKey))
        : EdnaAppMode.defaultForCurrentPlatform();
    // A mode saved on a desktop must not turn this instance into a server on a
    // platform which cannot run one.
    return mode.isSupportedOnCurrentPlatform ? mode : EdnaAppMode.client;
  }

  set mode(final EdnaAppMode mode) {
    _preferences
        .setString(_appModeKey, mode.name)
        .then(
          (_) => notifyListeners(),
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  set locale(final Locale? locale) {
    Future<bool> f;
    if (locale == null) {
      f = _preferences.remove(_appLocaleKey);
    } else {
      f = _preferences.setString(_appLocaleKey, locale.languageCode);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  Locale get locale {
    final languageCode = _isInitialized
        ? _preferences.getString(_appLocaleKey)
        : null;
    return languageCode == null
        ? Locale(Platform.localeName)
        : Locale.fromSubtags(languageCode: languageCode);
  }

  String? get journalDirOverride =>
      _isInitialized ? _preferences.getString(_appJournalDirOverrideKey) : null;

  set journalDirOverride(final String? path) {
    Future<bool> f;
    if (path == null || path.isEmpty) {
      f = _preferences.remove(_appJournalDirOverrideKey);
    } else {
      f = _preferences.setString(_appJournalDirOverrideKey, path);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The id of the paired server a client talks to, see `EdnaTrust.servers`;
  /// `null` as long as none was picked.
  String? get serverId =>
      _isInitialized ? _preferences.getString(_appServerIdKey) : null;

  set serverId(final String? id) {
    Future<bool> f;
    if (id == null || id.isEmpty) {
      f = _preferences.remove(_appServerIdKey);
    } else {
      f = _preferences.setString(_appServerIdKey, id);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The OAuth2 client id Frontier issued for E.D.N.A., `null` as long as the
  /// player did not configure one.
  ///
  /// Frontier hands these out per application and asks developers not to ship
  /// theirs in open source code, see
  /// <https://hosting.zaonce.net/docs/oauth2/instructions.html>, so every player
  /// has to enter their own.
  String? get frontierClientId =>
      _isInitialized ? _preferences.getString(_frontierClientIdKey) : null;

  set frontierClientId(final String? clientId) {
    Future<bool> f;
    if (clientId == null || clientId.isEmpty) {
      f = _preferences.remove(_frontierClientIdKey);
    } else {
      f = _preferences.setString(_frontierClientIdKey, clientId);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The address Frontier sends the player back to, empty while E.D.N.A. is
  /// to pick one itself, see `FrontierAuth.redirectUri`.
  ///
  /// Only meaningful for a [frontierClientId] registered for exactly this
  /// address.
  String get frontierRedirectUri => _isInitialized
      ? _preferences.getString(_frontierRedirectUriKey) ?? ''
      : '';

  set frontierRedirectUri(final String? uri) {
    Future<bool> f;
    if (uri == null || uri.isEmpty) {
      f = _preferences.remove(_frontierRedirectUriKey);
    } else {
      f = _preferences.setString(_frontierRedirectUriKey, uri);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The secret belonging to [frontierClientId], empty for client ids which log
  /// in without one.
  ///
  /// This is only ever read by an instance in server mode, which is the one
  /// talking to Frontier, see `FrontierAuth`.
  String get frontierClientSecret => _isInitialized
      ? _preferences.getString(_frontierClientSecretKey) ?? ''
      : '';

  set frontierClientSecret(final String? secret) {
    Future<bool> f;
    if (secret == null || secret.isEmpty) {
      f = _preferences.remove(_frontierClientSecretKey);
    } else {
      f = _preferences.setString(_frontierClientSecretKey, secret);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The Frontier login of the player of this machine, serialized, `null` if
  /// nobody is logged in.
  ///
  /// This holds a refresh token, which is as good as a password for the
  /// Frontier APIs of the player. It lives in the preferences of the desktop
  /// build, i.e. unprotected on the machine of the player - the same place
  /// Elite Dangerous keeps the credentials of the player and the same place
  /// Frontier expects a standalone installation to keep them.
  String? get frontierSession =>
      _isInitialized ? _preferences.getString(_frontierSessionKey) : null;

  set frontierSession(final String? session) {
    Future<bool> f;
    if (session == null || session.isEmpty) {
      f = _preferences.remove(_frontierSessionKey);
    } else {
      f = _preferences.setString(_frontierSessionKey, session);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The API key EDSM knows the commander by, `null` as long as the player
  /// configured none.
  ///
  /// EDSM hands it out on the API key page of an account, see
  /// <https://www.edsm.net/en/settings/api>. It belongs to one commander: it is
  /// only used once `EdsmAccount` confirmed that this is the commander of the
  /// journal.
  String? get edsmApiKey =>
      _isInitialized ? _preferences.getString(_edsmApiKey) : null;

  set edsmApiKey(final String? apiKey) {
    final value = apiKey?.trim();
    final Future<bool> f = value == null || value.isEmpty
        ? _preferences.remove(_edsmApiKey)
        : _preferences.setString(_edsmApiKey, value);
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// What the player set up for a rescue group (`fuelRats`, `hullSeals`),
  /// by [field]: `nickname`, the one registered with their account at the
  /// group's website, or `server`, the IRC server to use. `null` if not set.
  /// Never a password, see `RescueNetwork`.
  String? rescueSetting(final String group, final String field) =>
      _isInitialized
      ? _preferences.getString('$_rescueKeyPrefix$group.$field')
      : null;

  void setRescueSetting(
    final String group,
    final String field,
    final String? value,
  ) {
    final key = '$_rescueKeyPrefix$group.$field';
    final f = value == null || value.isEmpty
        ? _preferences.remove(key)
        : _preferences.setString(key, value);
    f.then(
      (_) => notifyListeners(),
      onError: (Object error, StackTrace stackTrace) =>
          logger.e('Failed to save $key', error: error, stackTrace: stackTrace),
    );
  }

  /// The API key Inara knows this installation and the player by, `null` as
  /// long as the player configured none.
  ///
  /// Inara issues these per application and per account, see
  /// <https://inara.cz/elite/inara-api-docs/>, and knows nothing of the logins
  /// Frontier hands out, so both have to be configured on their own.
  String? get inaraApiKey =>
      _isInitialized ? _preferences.getString(_inaraApiKey) : null;

  set inaraApiKey(final String? apiKey) {
    Future<bool> f;
    if (apiKey == null || apiKey.isEmpty) {
      f = _preferences.remove(_inaraApiKey);
    } else {
      f = _preferences.setString(_inaraApiKey, apiKey);
    }
    f.then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// How dates and times are shown on this device: local time unless the
  /// player chose the game's.
  TimeDisplay get timeDisplay => _isInitialized
      ? TimeDisplay.values.asNameMap()[_preferences.getString(
              _appTimeDisplayKey,
            )] ??
            TimeDisplay.local
      : TimeDisplay.local;

  set timeDisplay(final TimeDisplay value) {
    _preferences
        .setString(_appTimeDisplayKey, value.name)
        .then(
          (_) {
            notifyListeners();
            return true;
          },
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  /// Whether the HUD moves and glows like the one of the cockpit: the
  /// backdrop breathes, pages flicker up. On until the player says otherwise.
  bool get hudEffects =>
      _isInitialized ? _preferences.getBool(_appHudEffectsKey) ?? true : true;

  set hudEffects(final bool enabled) {
    _preferences
        .setBool(_appHudEffectsKey, enabled)
        .then(
          (_) {
            notifyListeners();
            return true;
          },
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  /// The smallest and largest size the log database may be given, and the
  /// one it has until the player chooses, in MB (1,000,000 bytes).
  static const int logMinMegabytes = 100;
  static const int logMaxMegabytesLimit = 1000;
  static const int logDefaultMegabytes = 100;

  /// How large the log database of the debug page may grow, in MB; always
  /// between [logMinMegabytes] and [logMaxMegabytesLimit].
  int get logMaxMegabytes =>
      (_isInitialized
              ? _preferences.getInt(_debugLogMaxMegabytesKey) ??
                    logDefaultMegabytes
              : logDefaultMegabytes)
          .clamp(logMinMegabytes, logMaxMegabytesLimit);

  /// [logMaxMegabytes] in bytes.
  int get logMaxBytes => logMaxMegabytes * 1000 * 1000;

  set logMaxMegabytes(final int megabytes) {
    _preferences
        .setInt(
          _debugLogMaxMegabytesKey,
          megabytes.clamp(logMinMegabytes, logMaxMegabytesLimit),
        )
        .then(
          (_) {
            notifyListeners();
            return true;
          },
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  /// Whether the expert settings are shown in the preferences, e.g. the Frontier
  /// login. Off until the player says otherwise, as those rarely need a change.
  bool get expertMode =>
      _isInitialized ? _preferences.getBool(_appExpertModeKey) ?? false : false;

  set expertMode(final bool enabled) {
    _preferences
        .setBool(_appExpertModeKey, enabled)
        .then(
          (_) {
            notifyListeners();
            return true;
          },
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  /// Whether the player lets E.D.N.A. hand their journal events to Inara, off
  /// until they say otherwise.
  ///
  /// What is handed over is what `inaraEventOf` picks out of the journal, and
  /// only by the instance which reads that journal, see `Inara`.
  ///
  /// Never on without an Inara API key: nothing goes to Inara without one,
  /// whatever was switched on before the key was removed.
  bool get inaraSendData =>
      _isInitialized &&
      (inaraApiKey?.isNotEmpty ?? false) &&
      (_preferences.getBool(_inaraSendDataKey) ?? false);

  /// The time of the newest event of the journal Inara was handed - or, until
  /// anything was, of the moment [inaraSendData] was switched on. Nothing of
  /// the journal at or before it is sent: the journal is replayed from the
  /// start of the session whenever E.D.N.A. starts, and Inara would otherwise
  /// get the same jumps and dockings again, see `Inara`.
  DateTime? get inaraSentUntil => _isInitialized
      ? DateTime.tryParse(_preferences.getString(_inaraSentUntilKey) ?? '')
      : null;

  set inaraSentUntil(final DateTime? until) {
    if (!_isInitialized) return;
    // Not told to the listeners: nothing is shown of it.
    unawaited(
      until == null
          ? _preferences.remove(_inaraSentUntilKey)
          : _preferences.setString(
              _inaraSentUntilKey,
              until.toUtc().toIso8601String(),
            ),
    );
  }

  set inaraSendData(final bool enabled) {
    // Switched on: only what happens from now on goes to Inara.
    if (enabled && !(_preferences.getBool(_inaraSendDataKey) ?? false)) {
      inaraSentUntil = DateTime.now();
    }
    _preferences
        .setBool(_inaraSendDataKey, enabled)
        .then(
          (_) {
            notifyListeners();
            return true;
          },
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  /// Whether the player lets E.D.N.A. send their journal to their EDSM
  /// travel log, off until they say otherwise; see `EdsmJournalUpload`.
  ///
  /// Never on without an EDSM API key: nothing goes to EDSM without one,
  /// whatever was switched on before the key was removed.
  bool get edsmSendData =>
      _isInitialized &&
      (edsmApiKey?.isNotEmpty ?? false) &&
      _edsmSendDataStored;

  bool get _edsmSendDataStored =>
      _preferences.getBool(_edsmSendDataKey) ?? false;

  /// Since when [edsmSendData] is on: older events are not sent.
  DateTime? get edsmSendDataSince => _isInitialized
      ? DateTime.tryParse(_preferences.getString(_edsmSendDataSinceKey) ?? '')
      : null;

  set edsmSendData(final bool enabled) {
    if (!_isInitialized) return;
    // Switched on just now: from now on. Already on: since then.
    final since = enabled && !_edsmSendDataStored
        ? DateTime.now().toUtc().toIso8601String()
        : null;
    Future.wait([
      _preferences.setBool(_edsmSendDataKey, enabled),
      if (since != null)
        _preferences.setString(_edsmSendDataSinceKey, since)
      else if (!enabled)
        _preferences.remove(_edsmSendDataSinceKey),
    ]).then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The journal events waiting for EDSM, as JSON: kept over a restart.
  List<String> get edsmJournalQueue => _isInitialized
      ? _preferences.getStringList(_edsmQueueKey) ?? const []
      : const [];

  set edsmJournalQueue(final List<String> events) {
    if (!_isInitialized) return;
    // No listeners: nothing shown depends on it, and it changes often.
    unawaited(_preferences.setStringList(_edsmQueueKey, events));
  }

  /// Whether the player lets E.D.N.A. send what they find to EDDN, off until
  /// they say otherwise; see `EddnUpload`.
  /// The colours a server instance shows, and tells its clients: those of
  /// the game unless the player chose others.
  HudScheme get hudScheme => _isInitialized
      ? HudScheme.tryParse(_preferences.getString(_hudSchemeKey)) ??
            HudScheme.game
      : HudScheme.game;

  set hudScheme(final HudScheme value) {
    if (!_isInitialized) return;
    _save([_preferences.setString(_hudSchemeKey, value.name)]);
  }

  /// The colours a client got from its server last, see `HudColors.toJson`:
  /// shown from the start until the server tells again.
  Object? get rememberedHud {
    if (!_isInitialized) return null;
    final text = _preferences.getString(_hudRememberedKey);
    if (text == null) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  /// Remembers [value] quietly: nothing else changes with it.
  set rememberedHud(final Object? value) {
    if (!_isInitialized) return;
    final text = jsonEncode(value);
    if (_preferences.getString(_hudRememberedKey) == text) return;
    unawaited(_preferences.setString(_hudRememberedKey, text));
  }

  /// Whether a server instance lets AI assistants on this computer read the
  /// game, see `McpServer`. Off until the player turns it on.
  bool get mcpEnabled =>
      _isInitialized ? _preferences.getBool(_mcpEnabledKey) ?? false : false;

  /// The token MCP clients have to present, made when the server is first
  /// turned on and whenever the player asks for a new one.
  String get mcpToken =>
      _isInitialized ? _preferences.getString(_mcpTokenKey) ?? '' : '';

  set mcpEnabled(final bool enabled) {
    if (!_isInitialized) return;
    _save([
      _preferences.setBool(_mcpEnabledKey, enabled),
      if (enabled && mcpToken.isEmpty)
        _preferences.setString(_mcpTokenKey, generateWebToken()),
    ]);
  }

  /// Replaces [mcpToken]: clients with the old one are shut out.
  void renewMcpToken() {
    if (!_isInitialized) return;
    _save([_preferences.setString(_mcpTokenKey, generateWebToken())]);
  }

  void _save(final List<Future<bool>> writes) {
    Future.wait(writes).then(
      (_) => notifyListeners(),
      onError: (final Object error, final StackTrace stackTrace) => logger.e(
        'Error while saving settings.',
        error: error,
        stackTrace: stackTrace,
      ),
    );
  }

  bool get eddnSendData =>
      _isInitialized ? _preferences.getBool(_eddnSendDataKey) ?? false : false;

  /// Since when [eddnSendData] is on: older events are not sent.
  DateTime? get eddnSendDataSince => _isInitialized
      ? DateTime.tryParse(_preferences.getString(_eddnSendDataSinceKey) ?? '')
      : null;

  set eddnSendData(final bool enabled) {
    if (!_isInitialized) return;
    final since = enabled && !eddnSendData
        ? DateTime.now().toUtc().toIso8601String()
        : null;
    Future.wait([
      _preferences.setBool(_eddnSendDataKey, enabled),
      if (since != null)
        _preferences.setString(_eddnSendDataSinceKey, since)
      else if (!enabled)
        _preferences.remove(_eddnSendDataSinceKey),
    ]).then(
      (_) {
        notifyListeners();
        return true;
      },
      onError: (error, stackTrace) {
        logger.e(
          'Error while saving settings.',
          error: error,
          stackTrace: stackTrace is StackTrace ? stackTrace : null,
        );
        return false;
      },
    );
  }

  /// The messages waiting for EDDN, as JSON: kept over a restart.
  List<String> get eddnQueue => _isInitialized
      ? _preferences.getStringList(_eddnQueueKey) ?? const []
      : const [];

  set eddnQueue(final List<String> messages) {
    if (!_isInitialized) return;
    unawaited(_preferences.setStringList(_eddnQueueKey, messages));
  }

  /// The feed categories (`FeedCategory.name`) which show no toast on this
  /// device. Per device: a phone next to the keyboard may want fewer toasts
  /// than a tablet on the side.
  Set<String> get feedNoToast => _isInitialized
      ? {...?_preferences.getStringList(_feedNoToastKey)}
      : const {};

  set feedNoToast(final Set<String> categories) =>
      _saveList(_feedNoToastKey, categories);

  /// The feed categories which this device leaves out of the feed page.
  Set<String> get feedHidden => _isInitialized
      ? {...?_preferences.getStringList(_feedHiddenKey)}
      : const {};

  set feedHidden(final Set<String> categories) =>
      _saveList(_feedHiddenKey, categories);

  /// The materials this device highlights in prospector results, by the
  /// name the journal gives them (e.g. `Painite`).
  Set<String> get miningHighlights => _isInitialized
      ? {...?_preferences.getStringList(_miningHighlightsKey)}
      : const {};

  set miningHighlights(final Set<String> materials) =>
      _saveList(_miningHighlightsKey, materials);

  /// How this device orders the materials list, the name of a
  /// `MaterialSort`; `null` for the default.
  String? get materialsSort =>
      _isInitialized ? _preferences.getString(_materialsSortKey) : null;

  set materialsSort(final String? value) {
    if (!_isInitialized || value == null) return;
    _preferences
        .setString(_materialsSortKey, value)
        .then(
          (_) => notifyListeners(),
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  void _saveList(final String key, final Set<String> values) {
    if (!_isInitialized) return;
    _preferences
        .setStringList(key, values.toList()..sort())
        .then(
          (_) {
            notifyListeners();
            return true;
          },
          onError: (error, stackTrace) {
            logger.e(
              'Error while saving settings.',
              error: error,
              stackTrace: stackTrace is StackTrace ? stackTrace : null,
            );
            return false;
          },
        );
  }

  EdnaAppSettings._internal();
}
