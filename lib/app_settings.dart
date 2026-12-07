import 'dart:io' show Platform;

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:flutter/material.dart' show ChangeNotifier, Locale, ThemeMode;
import 'package:logger/logger.dart' show Logger;
import 'package:shared_preferences/shared_preferences.dart';

final logger = Logger();

const _appThemeKey = 'app.theme';
const _appLocaleKey = 'app.locale';
const _appModeKey = 'app.mode';
const _appJournalDirOverrideKey = 'app.journalDirOverride';
const _appExpertModeKey = 'app.expertMode';
const _appServerHostKey = 'app.serverHost';
const _appServerPortKey = 'app.serverPort';
const _frontierClientIdKey = 'frontier.clientId';
const _frontierClientSecretKey = 'frontier.clientSecret';
const _frontierRedirectUriKey = 'frontier.redirectUri';
const _frontierSessionKey = 'frontier.session';
const _inaraApiKey = 'inara.apiKey';
const _inaraSendDataKey = 'inara.sendData';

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

  set themeMode(final ThemeMode? themeMode) {
    Future<bool> f;
    if (themeMode == null) {
      f = _preferences.remove(_appThemeKey);
    } else {
      f = _preferences.setString(_appThemeKey, themeMode.name);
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

  ThemeMode get themeMode => _isInitialized
      ? (ThemeMode.values.asNameMap()[_preferences.getString(_appThemeKey)] ??
            ThemeMode.system)
      : ThemeMode.system;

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

  String? get serverHost =>
      _isInitialized ? _preferences.getString(_appServerHostKey) : null;

  set serverHost(final String? host) {
    Future<bool> f;
    if (host == null || host.isEmpty) {
      f = _preferences.remove(_appServerHostKey);
    } else {
      f = _preferences.setString(_appServerHostKey, host);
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

  int? get serverPort =>
      _isInitialized ? _preferences.getInt(_appServerPortKey) : null;

  set serverPort(final int? port) {
    Future<bool> f;
    if (port == null) {
      f = _preferences.remove(_appServerPortKey);
    } else {
      f = _preferences.setInt(_appServerPortKey, port);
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
  bool get inaraSendData =>
      _isInitialized ? _preferences.getBool(_inaraSendDataKey) ?? false : false;

  set inaraSendData(final bool enabled) {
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

  EdnaAppSettings._internal();
}
