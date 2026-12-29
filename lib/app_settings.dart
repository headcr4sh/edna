import 'package:edna/l10n/dates.dart' show TimeDisplay;
import 'dart:async' show unawaited;

import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/camera/screenshot_format.dart' show ScreenshotFormat;
import 'package:edna/exploration/survey_options.dart' show SurveyOptions;
import 'package:edna/inara/inara_topics.dart' show InaraTopic;
import 'package:edna/galaxy_map/flight_history.dart' show FlightHistoryFilter;
import 'package:edna/galaxy_map/view/map_options.dart' show GalaxyMapOptions;
import 'package:edna/input/dark_mount_colours.dart';
import 'package:edna/input/dark_mount_layout.dart';
import 'package:edna/input/display_keys.dart' show DisplayKeyFunction;
import 'package:edna/input/x52_display.dart'
    show X52Colour, X52Light, X52Mode, x52MaxBacklightTimeout, x52MaxBrightness;
import 'package:edna/input/x52_mode_actions.dart' show X52ModeAction;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/theme/hud_colors.dart' show HudScheme;
import 'package:edna/network/web_client.dart' show generateWebToken;
import 'package:edna/inara/inara_api.dart' show inaraBuiltInGenericApiKey;
import 'package:edna/secrets/secrets.dart' show Secrets;
import 'package:edna/frontier/frontier_oauth.dart'
    show frontierBuiltInClientId, frontierClientIdOf;
import 'package:edna/window/overlay_panel.dart'
    show
        OverlayAppearance,
        defaultOverlayAppearance,
        maxOverlayOpacity,
        minOverlayOpacity;
import 'package:flutter/foundation.dart' show ValueListenable, kDebugMode;
import 'package:material_ui/material_ui.dart'
    show ChangeNotifier, Locale, ValueNotifier;
import 'package:logger/logger.dart' show Logger;
import 'package:edna/preferences.dart' show Preferences, preferences;

final logger = Logger();

enum OrreryAA { auto, none, fxaa, msaa }

enum TradeLinkMode { off, focus, all }

const _appLocaleKey = 'app.locale';
const _appModeKey = 'app.mode';
const _appJournalDirOverrideKey = 'app.journalDirOverride';
const _orreryAAKey = 'app.orreryAA';
const _appHudEffectsKey = 'app.hudEffects';
const _appHudAmbientKey = 'app.hudAmbient';
const _gameOverlayKey = 'window.gameOverlay';
const _gameOverlayVisorCurvatureKey = 'window.gameOverlayVisorCurvature';
const _gameOverlayVisorCurvaturePercentKey =
    'window.gameOverlayVisorCurvaturePercent';
const _gameOverlayHorizontalCurvatureKey =
    'window.gameOverlayHorizontalCurvature';
const _gameOverlayVerticalCurvatureKey = 'window.gameOverlayVerticalCurvature';
const _gameOverlayBackgroundOpacityKey = 'window.gameOverlayBackgroundOpacity';
const _gameOverlayDebugKey = 'window.gameOverlayDebug';
const _inputX52DisplayKey = 'input.x52Display';
const _inputX52ColoursKey = 'input.x52Colours';
const _inputX52BrightnessKey = 'input.x52Brightness';
const _inputX52BacklightTimeoutKey = 'input.x52BacklightTimeout';
const _inputX52MouseKey = 'input.x52Mouse';
const _inputX52PinkieShiftKey = 'input.x52PinkieShift';
const _inputX52ActivityWheelKey = 'input.x52ActivityWheel';
const _inputX52OverlayWheelKey = 'input.x52OverlayWheel';
const _inputX52ModeActionKey = 'input.x52ModeAction';
const _razerChromaKey = 'hardware.razerChroma';
const _razerChromaOffKey = 'hardware.razerChromaOff';
const _qmkLightsKey = 'hardware.qmkLights';
const _qmkLightsOffKey = 'hardware.qmkLightsOff';
const _darkMountKey = 'hardware.darkMount';
const _darkMountLayoutKey = 'hardware.darkMountLayout';
const _darkMountColoursKey = 'hardware.darkMountColours';
const _darkMountPaletteKey = 'hardware.darkMountPalette';
const _darkMountKeysOnKey = 'hardware.darkMountKeysOn';
const _darkMountKeysKey = 'hardware.darkMountKeys';
const _convertScreenshotsKey = 'camera.convertScreenshots';
const _screenshotFormatKey = 'camera.screenshotFormat';
const _screenshotJpegQualityKey = 'camera.screenshotJpegQuality';
const _screenshotWebpLosslessKey = 'camera.screenshotWebpLossless';
const _screenshotWebpQualityKey = 'camera.screenshotWebpQuality';
const _archiveOriginalScreenshotsKey = 'camera.archiveOriginalScreenshots';
const _appTimeDisplayKey = 'app.timeDisplay';
const _debugLogMaxMegabytesKey = 'debug.logMaxMegabytes';
const _appServerIdKey = 'app.serverId';
const _frontierClientIdKey = 'frontier.clientId';
const _inaraApiKey = 'inara.apiKey';
const _inaraApplicationKey = 'inara.applicationKey';
const _rescueKeyPrefix = 'rescue.';
const _inaraSendDataKey = 'inara.sendData';
const _inaraSentUntilKey = 'inara.sentUntil';
const _inaraTopicsOffKey = 'inara.topicsOff';
const _inaraPausedUntilKey = 'inara.pausedUntil';
const _edsmSentUntilKey = 'edsm.sentUntil';
const _edsmApiKey = 'edsm.apiKey';
const _edsmSendDataKey = 'edsm.sendData';
const _edsmSendDataSinceKey = 'edsm.sendDataSince';
const _edsmQueueKey = 'edsm.journalQueue';
const _eddnSendDataKey = 'eddn.sendData';
const _eddnSendDataSinceKey = 'eddn.sendDataSince';
const _eddnQueueKey = 'eddn.queue';
const _sqlHistoryPrefix = 'debug.sqlHistory.';
const _mcpEnabledKey = 'mcp.enabled';
const _edcasFetchDataKey = 'edcas.fetchData';
const _spanshColoniesKey = 'spansh.colonies';
const _edastroFetchDataKey = 'edastro.fetchData';
const _edastroSendDataKey = 'edastro.sendData';
const _edastroSentUntilKey = 'edastro.sentUntil';
const _telemetryEnabledKey = 'telemetry.enabled';
const _telemetryEndpointKey = 'telemetry.endpoint';
const _telemetryHeadersKey = 'telemetry.headers';
const _telemetryLogsKey = 'telemetry.logs';
const _telemetryMetricsKey = 'telemetry.metrics';
const _hudSchemeKey = 'hud.scheme';
const _hudRememberedKey = 'hud.remembered';
const _lastPageKey = 'navigation.lastPage';
const _contentMaximizedKey = 'navigation.contentMaximized';
const _tradeLinkModeKey = 'colonisation.tradeLinkMode';
const _planningModeKey = 'colonisation.planningMode';
const _shoppingSystemKey = 'colonisation.shoppingSystem';
const _pilotActivityKey = 'navigation.activity';
const _mcpTokenKey = 'mcp.token';
const _feedNoToastKey = 'feed.noToast';
const _feedHiddenKey = 'feed.hidden';
const _galaxyLayersKey = 'galaxy.layers';
const _galaxyHistoryFilterKey = 'galaxy.historyFilter';
const _galaxyMapOptionsKey = 'galaxy.mapOptions';
const _surveyOptionsKey = 'explore.interestingBodies';
const _miningHighlightsKey = 'mining.highlights';
const _materialsSortKey = 'materials.sort';

/// The settings which are secrets: kept in the credential store of the
/// system, see [Secrets].
const settingsSecretKeys = [
  _inaraApiKey,
  _edsmApiKey,
  _mcpTokenKey,
  _telemetryHeadersKey,
];

class EdnaAppSettings with ChangeNotifier {
  /// Only debug builds may publish game data, even with saved opt-ins.
  static const communityUploads = kDebugMode;

  static final EdnaAppSettings _instance = EdnaAppSettings._internal();

  factory EdnaAppSettings() => _instance;

  late Preferences _preferences;
  bool _isInitialized = false;

  Future<EdnaAppSettings> initialize() async {
    _preferences = await preferences();
    await Secrets.instance.load(settingsSecretKeys);
    await _moveInaraApplicationKey();
    _isInitialized = true;
    _darkMountColours = null;
    _overlayAppearance.value = _readOverlayAppearance();
    notifyListeners();
    return this;
  }

  /// Earlier builds kept the generic Inara key in the credential store; it
  /// is no secret (see [inaraApplicationKey]) and moves to the preferences.
  /// Only a build without a key of its own looks, as only it reads one.
  Future<void> _moveInaraApplicationKey() async {
    if (inaraBuiltInGenericApiKey != null ||
        _preferences.getString(_inaraApplicationKey) != null) {
      return;
    }
    await Secrets.instance.load([_inaraApplicationKey]);
    final kept = Secrets.instance[_inaraApplicationKey];
    if (kept == null) return;
    await _preferences.setString(_inaraApplicationKey, kept);
    await Secrets.instance.write(_inaraApplicationKey, null);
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
    Future<void> f;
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

  /// The language chosen for the app, `null` to follow the device (see
  /// `deviceLocale`) - as well when the language chosen is not one the app
  /// has (any more).
  Locale? get locale {
    final languageCode = _isInitialized
        ? _preferences.getString(_appLocaleKey)
        : null;
    if (languageCode == null) return null;
    final locale = Locale.fromSubtags(languageCode: languageCode);
    return AppLocalizations.supportedLocales.contains(locale) ? locale : null;
  }

  String? get journalDirOverride =>
      _isInitialized ? _preferences.getString(_appJournalDirOverrideKey) : null;

  set journalDirOverride(final String? path) {
    Future<void> f;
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
    Future<void> f;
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

  /// The client id the player entered for the Frontier login, `null` if they
  /// entered none. Only used by a build without one of its own, see
  /// [frontierLoginClientId].
  String? get frontierClientId =>
      _isInitialized ? _preferences.getString(_frontierClientIdKey) : null;

  /// Keeps [clientId] if it is one (see `frontierClientIdOf`), and forgets
  /// the one kept otherwise.
  set frontierClientId(String? clientId) {
    clientId = frontierClientIdOf(clientId);
    Future<void> f;
    if (clientId == null) {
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

  /// The client id Frontier logins are made with: the one built into this
  /// build of E.D.N.A., else the one the player entered, `null` if there is
  /// none - then nobody can log in.
  String? get frontierLoginClientId =>
      frontierBuiltInClientId ?? frontierClientIdOf(frontierClientId);

  /// Keeps the secret setting [key] in the credential store, see [Secrets].
  void _secret(final String key, final String? value) =>
      _save([Secrets.instance.write(key, value).then((_) => true)]);

  /// The API key EDSM knows the commander by, `null` as long as the player
  /// configured none.
  ///
  /// EDSM hands it out on the API key page of an account, see
  /// <https://www.edsm.net/en/settings/api>. It belongs to one commander: it is
  /// only used once `EdsmAccount` confirmed that this is the commander of the
  /// journal.
  String? get edsmApiKey => Secrets.instance[_edsmApiKey];

  set edsmApiKey(final String? apiKey) => _secret(_edsmApiKey, apiKey?.trim());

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
  String? get inaraApiKey => Secrets.instance[_inaraApiKey];

  set inaraApiKey(final String? apiKey) => _secret(_inaraApiKey, apiKey);

  /// The generic key the developer entered for Inara's read-only questions,
  /// `null` if they entered none. Only used by a build without one of its
  /// own, see [inaraGenericApiKey]. A plain preference, as the Frontier
  /// client id: release builds carry theirs inside, for anyone to find.
  String? get inaraApplicationKey {
    final key = _isInitialized
        ? _preferences.getString(_inaraApplicationKey)
        : null;
    return key == null || key.isEmpty ? null : key;
  }

  set inaraApplicationKey(final String? key) {
    final value = key?.trim() ?? '';
    unawaited(
      (value.isEmpty
              ? _preferences.remove(_inaraApplicationKey)
              : _preferences.setString(_inaraApplicationKey, value))
          .then((_) => notifyListeners()),
    );
  }

  /// The generic key read-only questions go to Inara with: the one built
  /// into this build of E.D.N.A., else the one the developer entered, `null`
  /// if there is none. Never used to write, see `InaraApi.readOnly`.
  String? get inaraGenericApiKey =>
      inaraBuiltInGenericApiKey ?? inaraApplicationKey;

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

  OrreryAA get orreryAA {
    if (!_isInitialized) return OrreryAA.auto;
    final name = _preferences.getString(_orreryAAKey);
    return OrreryAA.values.where((mode) => mode.name == name).firstOrNull ??
        OrreryAA.auto;
  }

  set orreryAA(OrreryAA mode) {
    if (!_isInitialized || mode == orreryAA) return;
    _save([_preferences.setString(_orreryAAKey, mode.name)]);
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

  /// Whether, with [hudEffects], the scan lines and the light running along
  /// the rules and the moving planets of the logo are shown too. On until the
  /// player says otherwise.
  bool get hudAmbient =>
      _isInitialized ? _preferences.getBool(_appHudAmbientKey) ?? true : true;

  set hudAmbient(final bool enabled) {
    _preferences
        .setBool(_appHudAmbientKey, enabled)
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

  /// Whether a server instance shows the current system on the display of an
  /// X52 (Pro), see `X52Display`. Off until the player turns it on.
  bool get x52Display =>
      _isInitialized && (_preferences.getBool(_inputX52DisplayKey) ?? false);

  set x52Display(final bool enabled) {
    _preferences
        .setBool(_inputX52DisplayKey, enabled)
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

  /// Whether this desktop shows the HUD over Elite Dangerous.
  bool get gameOverlay =>
      _isInitialized && (_preferences.getBool(_gameOverlayKey) ?? false);

  set gameOverlay(final bool enabled) {
    if (!_isInitialized || enabled == gameOverlay) return;
    _save([_preferences.setBool(_gameOverlayKey, enabled)]);
  }

  final _overlayAppearance = ValueNotifier(defaultOverlayAppearance);

  /// The current overlay appearance, including changes while dragging.
  ValueListenable<OverlayAppearance> get overlayAppearance =>
      _overlayAppearance;

  OverlayAppearance _readOverlayAppearance() {
    final legacyCurvature =
        _preferences.getInt(_gameOverlayVisorCurvaturePercentKey) ??
        switch (_preferences.getBool(_gameOverlayVisorCurvatureKey)) {
          true => 25,
          false => 0,
          null => null,
        };
    return (
      horizontalCurvature:
          (_preferences.getInt(_gameOverlayHorizontalCurvatureKey) ??
                  legacyCurvature ??
                  defaultOverlayAppearance.horizontalCurvature)
              .clamp(0, 100),
      verticalCurvature:
          (_preferences.getInt(_gameOverlayVerticalCurvatureKey) ??
                  legacyCurvature ??
                  defaultOverlayAppearance.verticalCurvature)
              .clamp(0, 100),
      backgroundOpacity:
          (_preferences.getInt(_gameOverlayBackgroundOpacityKey) ??
                  defaultOverlayAppearance.backgroundOpacity)
              .clamp(minOverlayOpacity, maxOverlayOpacity),
    );
  }

  /// Updates the visible overlay straight away. Dragging does not write to disk.
  void previewOverlayAppearance({
    final int? horizontalCurvature,
    final int? verticalCurvature,
    final int? backgroundOpacity,
  }) {
    final current = overlayAppearance.value;
    _overlayAppearance.value = (
      horizontalCurvature:
          horizontalCurvature?.clamp(0, 100) ?? current.horizontalCurvature,
      verticalCurvature:
          verticalCurvature?.clamp(0, 100) ?? current.verticalCurvature,
      backgroundOpacity:
          backgroundOpacity?.clamp(minOverlayOpacity, maxOverlayOpacity) ??
          current.backgroundOpacity,
    );
  }

  /// Saves the current appearance after the player releases a slider.
  void saveOverlayAppearance() {
    if (!_isInitialized) return;
    final saved = _readOverlayAppearance();
    final current = overlayAppearance.value;
    if (saved == current) return;
    _save([
      if (saved.horizontalCurvature != current.horizontalCurvature)
        _preferences.setInt(
          _gameOverlayHorizontalCurvatureKey,
          current.horizontalCurvature,
        ),
      if (saved.verticalCurvature != current.verticalCurvature)
        _preferences.setInt(
          _gameOverlayVerticalCurvatureKey,
          current.verticalCurvature,
        ),
      if (saved.backgroundOpacity != current.backgroundOpacity)
        _preferences.setInt(
          _gameOverlayBackgroundOpacityKey,
          current.backgroundOpacity,
        ),
    ]);
  }

  /// Whether the overlay shows debug guides and test panels on this desktop.
  bool get gameOverlayDebug =>
      _isInitialized && (_preferences.getBool(_gameOverlayDebugKey) ?? false);

  set gameOverlayDebug(final bool enabled) {
    if (!_isInitialized || enabled == gameOverlayDebug) return;
    _save([_preferences.setBool(_gameOverlayDebugKey, enabled)]);
  }

  /// Convert screenshots as the game reports them in the live journal.
  bool get convertScreenshots =>
      _isInitialized && (_preferences.getBool(_convertScreenshotsKey) ?? false);

  set convertScreenshots(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_convertScreenshotsKey, enabled)]);
  }

  /// The format used for both live and manual screenshot conversion.
  ScreenshotFormat get screenshotFormat {
    final name = _isInitialized
        ? _preferences.getString(_screenshotFormatKey)
        : null;
    return ScreenshotFormat.values.asNameMap()[name] ?? ScreenshotFormat.png;
  }

  set screenshotFormat(final ScreenshotFormat format) {
    if (!_isInitialized) return;
    _save([_preferences.setString(_screenshotFormatKey, format.name)]);
  }

  int _screenshotQuality(final String key, final int fallback) => _isInitialized
      ? (_preferences.getInt(key) ?? fallback).clamp(1, 100)
      : fallback;

  void _saveScreenshotQuality(final String key, final int quality) {
    if (!_isInitialized) return;
    _save([_preferences.setInt(key, quality.clamp(1, 100))]);
  }

  /// JPEG quality, from 1 to 100.
  int get screenshotJpegQuality =>
      _screenshotQuality(_screenshotJpegQualityKey, 95);

  set screenshotJpegQuality(final int value) =>
      _saveScreenshotQuality(_screenshotJpegQualityKey, value);

  /// Preserve every pixel in WebP screenshots by default.
  bool get screenshotWebpLossless =>
      !_isInitialized ||
      (_preferences.getBool(_screenshotWebpLosslessKey) ?? true);

  set screenshotWebpLossless(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_screenshotWebpLosslessKey, enabled)]);
  }

  /// Quality of lossy WebP screenshots, independent of the JPEG setting.
  int get screenshotWebpQuality =>
      _screenshotQuality(_screenshotWebpQualityKey, 90);

  set screenshotWebpQuality(final int value) =>
      _saveScreenshotQuality(_screenshotWebpQualityKey, value);

  /// Archive each BMP after successful conversion, or delete it when disabled.
  bool get archiveOriginalScreenshots =>
      !_isInitialized ||
      (_preferences.getBool(_archiveOriginalScreenshotsKey) ?? true);

  set archiveOriginalScreenshots(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_archiveOriginalScreenshotsKey, enabled)]);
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

  /// Whether the player lets E.D.N.A. hand their journal events to Inara, off
  /// until they say otherwise.
  ///
  /// What is handed over is what `InaraJournal` picks out of the journal, and
  /// only by the instance which reads that journal, see `Inara`.
  ///
  /// Never on without an Inara API key: nothing goes to Inara without one,
  /// whatever was switched on before the key was removed.
  bool get inaraSendData =>
      communityUploads &&
      _isInitialized &&
      (inaraApiKey?.isNotEmpty ?? false) &&
      (_preferences.getBool(_inaraSendDataKey) ?? false);

  /// What of the journal the player keeps from Inara although sending is on,
  /// see [inaraSendData]; [InaraTopic.offByDefault] until they chose.
  Set<InaraTopic> get inaraTopicsOff {
    final names = _isInitialized
        ? _preferences.getStringList(_inaraTopicsOffKey)
        : null;
    if (names == null) return InaraTopic.offByDefault;
    return {
      for (final topic in InaraTopic.values)
        if (names.contains(topic.name)) topic,
    };
  }

  set inaraTopicsOff(final Set<InaraTopic> topics) {
    if (!_isInitialized) return;
    unawaited(
      _preferences
          .setStringList(_inaraTopicsOffKey, [for (final t in topics) t.name])
          .then((_) => notifyListeners()),
    );
  }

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

  /// Until when Inara is not asked at all, after a failure or its
  /// `Retry-After`: kept over a restart, see `Inara`.
  DateTime? get inaraPausedUntil => _isInitialized
      ? DateTime.tryParse(_preferences.getString(_inaraPausedUntilKey) ?? '')
      : null;

  set inaraPausedUntil(final DateTime? until) {
    if (!_isInitialized) return;
    unawaited(
      until == null
          ? _preferences.remove(_inaraPausedUntilKey)
          : _preferences.setString(
              _inaraPausedUntilKey,
              until.toUtc().toIso8601String(),
            ),
    );
  }

  /// The time of the newest journal event EDSM took or refused. Nothing of
  /// the journal at or before it is sent again when the journal is replayed,
  /// see `EdsmJournalUpload`.
  DateTime? get edsmSentUntil => _isInitialized
      ? DateTime.tryParse(_preferences.getString(_edsmSentUntilKey) ?? '')
      : null;

  set edsmSentUntil(final DateTime? until) {
    if (!_isInitialized) return;
    // Not told to the listeners: nothing is shown of it.
    unawaited(
      until == null
          ? _preferences.remove(_edsmSentUntilKey)
          : _preferences.setString(
              _edsmSentUntilKey,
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
      communityUploads &&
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
  Object? get rememberedHud => _readJson(_hudRememberedKey);

  Object? _readJson(final String key) {
    if (!_isInitialized) return null;
    final text = _preferences.getString(key);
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

  // Navigation belongs to this device. Save it without notifying the
  // settings listeners, which would reconfigure unrelated services.
  String? get lastPage =>
      _isInitialized ? _preferences.getString(_lastPageKey) : null;

  set lastPage(String page) {
    if (!_isInitialized || page == lastPage) return;
    unawaited(_preferences.setString(_lastPageKey, page));
  }

  bool get contentMaximized =>
      _isInitialized && _preferences.getBool(_contentMaximizedKey) == true;

  set contentMaximized(bool maximized) {
    if (!_isInitialized || maximized == contentMaximized) return;
    unawaited(_preferences.setBool(_contentMaximizedKey, maximized));
  }

  bool get simulateCompletion =>
      _isInitialized &&
      _preferences.getString(_planningModeKey) == 'simulation';

  set simulateCompletion(bool enabled) {
    if (!_isInitialized || enabled == simulateCompletion) return;
    unawaited(
      _preferences.setString(
        _planningModeKey,
        enabled ? 'simulation' : 'preview',
      ),
    );
  }

  TradeLinkMode get tradeLinkMode =>
      (_isInitialized
          ? TradeLinkMode.values.asNameMap()[_preferences.getString(
              _tradeLinkModeKey,
            )]
          : null) ??
      TradeLinkMode.focus;

  set tradeLinkMode(TradeLinkMode mode) {
    if (!_isInitialized || mode == tradeLinkMode) return;
    unawaited(_preferences.setString(_tradeLinkModeKey, mode.name));
  }

  /// Local shopping filter: current map, all sites or a named system.
  String get shoppingSystem =>
      (_isInitialized ? _preferences.getString(_shoppingSystemKey) : null) ??
      'current';

  set shoppingSystem(String value) {
    if (!_isInitialized || value == shoppingSystem) return;
    unawaited(_preferences.setString(_shoppingSystemKey, value));
  }

  /// The activity the pilot chose on this device.
  PilotActivity get pilotActivity =>
      (_isInitialized
          ? PilotActivity.values.asNameMap()[_preferences.getString(
              _pilotActivityKey,
            )]
          : null) ??
      PilotActivity.cruising;

  set pilotActivity(final PilotActivity activity) {
    if (!_isInitialized || activity == pilotActivity) return;
    _save([_preferences.setString(_pilotActivityKey, activity.name)]);
  }

  /// Whether a server instance lets AI assistants on this computer read the
  /// game, see `McpServer`. Off until the player turns it on.
  bool get mcpEnabled =>
      _isInitialized ? _preferences.getBool(_mcpEnabledKey) ?? false : false;

  /// The token MCP clients have to present, made when the server is first
  /// turned on and whenever the player asks for a new one.
  String get mcpToken => Secrets.instance[_mcpTokenKey] ?? '';

  set mcpEnabled(final bool enabled) {
    if (!_isInitialized) return;
    _save([
      _preferences.setBool(_mcpEnabledKey, enabled),
      if (enabled && mcpToken.isEmpty)
        Secrets.instance
            .write(_mcpTokenKey, generateWebToken())
            .then((_) => true),
    ]);
  }

  /// Replaces [mcpToken]: clients with the old one are shut out.
  void renewMcpToken() {
    if (!_isInitialized) return;
    _secret(_mcpTokenKey, generateWebToken());
  }

  /// Whether a server instance may ask Spansh for colonised systems, see
  /// `doc/spansh.md`. Off until the player turns it on: the Colonies layer
  /// of the Galaxy Map asks again wherever the map comes to rest.
  bool get spanshColonies => _isInitialized
      ? _preferences.getBool(_spanshColoniesKey) ?? false
      : false;

  set spanshColonies(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_spanshColoniesKey, enabled)]);
  }

  /// Whether a server instance may ask EDCAS about the systems the player
  /// is in, see `doc/edcas.md`. Off until the player turns it on: EDCAS
  /// publishes no API for other tools.
  bool get edcasFetchData => _isInitialized
      ? _preferences.getBool(_edcasFetchDataKey) ?? false
      : false;

  set edcasFetchData(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_edcasFetchDataKey, enabled)]);
  }

  /// Whether a server instance asks EDAstro about the system the player is
  /// in, see `doc/edastro.md`. Off until the player turns it on.
  bool get edastroFetchData => _isInitialized
      ? _preferences.getBool(_edastroFetchDataKey) ?? false
      : false;

  set edastroFetchData(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_edastroFetchDataKey, enabled)]);
  }

  /// Whether a server instance sends the journal events EDAstro collects -
  /// organisms scanned, fleet carriers - to it, see `EdastroUpload`. Off
  /// until the player turns it on.
  bool get edastroSendData => communityUploads && _isInitialized
      ? _preferences.getBool(_edastroSendDataKey) ?? false
      : false;

  set edastroSendData(final bool enabled) {
    if (!_isInitialized) return;
    // Switched on: only what happens from now on goes to EDAstro.
    if (enabled && !edastroSendData) edastroSentUntil = DateTime.now();
    _save([_preferences.setBool(_edastroSendDataKey, enabled)]);
  }

  /// The time of the newest journal event EDAstro was handed - or of the
  /// moment [edastroSendData] was switched on. Nothing at or before it is sent
  /// again when the journal is replayed, see `EdastroUpload`.
  DateTime? get edastroSentUntil => _isInitialized
      ? DateTime.tryParse(_preferences.getString(_edastroSentUntilKey) ?? '')
      : null;

  set edastroSentUntil(final DateTime? until) {
    if (!_isInitialized) return;
    // Not told to the listeners: nothing is shown of it.
    unawaited(
      until == null
          ? _preferences.remove(_edastroSentUntilKey)
          : _preferences.setString(
              _edastroSentUntilKey,
              until.toUtc().toIso8601String(),
            ),
    );
  }

  /// Whether a server instance sends telemetry to an OpenTelemetry
  /// endpoint of the player's, see `Telemetry`. Off until they turn it on.
  bool get telemetryEnabled => _isInitialized
      ? _preferences.getBool(_telemetryEnabledKey) ?? false
      : false;

  set telemetryEnabled(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_telemetryEnabledKey, enabled)]);
  }

  /// The base address of the OTLP/HTTP endpoint, empty for the default, see
  /// `Telemetry.endpoint`.
  String get telemetryEndpoint =>
      _isInitialized ? _preferences.getString(_telemetryEndpointKey) ?? '' : '';

  set telemetryEndpoint(final String endpoint) {
    if (!_isInitialized) return;
    _save([
      endpoint.isEmpty
          ? _preferences.remove(_telemetryEndpointKey)
          : _preferences.setString(_telemetryEndpointKey, endpoint),
    ]);
  }

  /// The headers sent with every export, as `OTEL_EXPORTER_OTLP_HEADERS`
  /// has them: `key=value,key=value`. A secret: they carry credentials.
  String get telemetryHeaders => Secrets.instance[_telemetryHeadersKey] ?? '';

  set telemetryHeaders(final String headers) =>
      _secret(_telemetryHeadersKey, headers.isEmpty ? null : headers);

  /// Whether the log is sent, once telemetry is on.
  bool get telemetryLogs =>
      _isInitialized ? _preferences.getBool(_telemetryLogsKey) ?? true : true;

  set telemetryLogs(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_telemetryLogsKey, enabled)]);
  }

  /// Whether the metrics are sent, once telemetry is on.
  bool get telemetryMetrics => _isInitialized
      ? _preferences.getBool(_telemetryMetricsKey) ?? true
      : true;

  set telemetryMetrics(final bool enabled) {
    if (!_isInitialized) return;
    _save([_preferences.setBool(_telemetryMetricsKey, enabled)]);
  }

  void _save(final List<Future<void>> writes) {
    Future.wait(writes).then(
      (_) => notifyListeners(),
      onError: (final Object error, final StackTrace stackTrace) => logger.e(
        'Error while saving settings.',
        error: error,
        stackTrace: stackTrace,
      ),
    );
  }

  bool get eddnSendData => communityUploads && _isInitialized
      ? _preferences.getBool(_eddnSendDataKey) ?? false
      : false;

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

  /// The queries of the debug page in [database], the latest first, see
  /// `SqlHistory`.
  List<String> sqlHistory(final String database) => _isInitialized
      ? _preferences.getStringList('$_sqlHistoryPrefix$database') ?? const []
      : const [];

  void setSqlHistory(final String database, final List<String> queries) {
    if (!_isInitialized) return;
    final key = '$_sqlHistoryPrefix$database';
    unawaited(
      queries.isEmpty
          ? _preferences.remove(key)
          : _preferences.setStringList(key, queries),
    );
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

  /// Enabled Galaxy Map layers by name. An empty set hides all layers,
  /// while null leaves the map's defaults in effect.
  Set<String>? get galaxyLayers => _isInitialized
      ? _preferences.getStringList(_galaxyLayersKey)?.toSet()
      : null;

  set galaxyLayers(final Set<String>? layers) {
    if (layers != null) _saveList(_galaxyLayersKey, layers);
  }

  FlightHistoryFilter get galaxyHistoryFilter =>
      FlightHistoryFilter.fromSettings(
        _isInitialized
            ? _preferences.getStringList(_galaxyHistoryFilterKey)
            : null,
      );

  set galaxyHistoryFilter(final FlightHistoryFilter filter) {
    if (!_isInitialized) return;
    _save([
      _preferences.setStringList(_galaxyHistoryFilterKey, filter.toSettings()),
    ]);
  }

  /// The Galaxy Map's camera and rendering settings on this device.
  GalaxyMapOptions get galaxyMapOptions =>
      GalaxyMapOptions.fromJson(_readJson(_galaxyMapOptionsKey));

  set galaxyMapOptions(final GalaxyMapOptions options) {
    if (!_isInitialized) return;
    _save([
      options.isDefault
          ? _preferences.remove(_galaxyMapOptionsKey)
          : _preferences.setString(_galaxyMapOptionsKey, jsonEncode(options)),
    ]);
  }

  /// The criteria used by Explore on this device.
  SurveyOptions get surveyOptions =>
      SurveyOptions.fromJson(_readJson(_surveyOptionsKey));

  set surveyOptions(final SurveyOptions options) {
    if (!_isInitialized) return;
    final values = options.toJson();
    _save([
      values.isEmpty
          ? _preferences.remove(_surveyOptionsKey)
          : _preferences.setString(_surveyOptionsKey, jsonEncode(values)),
    ]);
  }

  /// The key of a preference of the X52 in [mode]. A mode with none yet
  /// starts from the one setting of earlier versions, the plain [key].
  String _x52Key(final String key, final X52Mode mode) => '$key.${mode.name}';

  T? _x52Value<T>(
    final String key,
    final X52Mode mode,
    final T? Function(String key) read,
  ) => read(_x52Key(key, mode)) ?? read(key);

  /// The colours the player chose for the lights of the X52 in [mode], see
  /// `X52Display`: only those which differ from the colour after power-on.
  Map<X52Light, X52Colour> x52Colours(final X52Mode mode) {
    if (!_isInitialized) return const {};
    final text = _x52Value(_inputX52ColoursKey, mode, _preferences.getString);
    if (text == null) return const {};
    try {
      final json = jsonDecode(text);
      if (json is! Map) return const {};
      final lights = X52Light.values.asNameMap();
      final colours = X52Colour.values.asNameMap();
      return {
        for (final MapEntry(:key, :value) in json.entries)
          if ((lights[key], colours[value]) case (
            final light?,
            final colour?,
          ) when light.colours.contains(colour))
            light: colour,
      };
    } on FormatException {
      return const {};
    }
  }

  /// Gives [light] the [colour] in [mode].
  void setX52Colour(
    final X52Mode mode,
    final X52Light light,
    final X52Colour colour,
  ) {
    if (!_isInitialized) return;
    final colours = {...x52Colours(mode), light: colour}
      ..removeWhere((final light, final colour) => colour == light.powerOn);
    _save([
      _preferences.setString(
        _x52Key(_inputX52ColoursKey, mode),
        jsonEncode({
          for (final MapEntry(:key, :value) in colours.entries)
            key.name: value.name,
        }),
      ),
    ]);
  }

  /// How bright the display of the X52 is in [mode], 0 (dark) to
  /// [x52MaxBrightness] (as after power-on), see `X52Display`.
  int x52Brightness(final X52Mode mode) => _isInitialized
      ? (_x52Value(_inputX52BrightnessKey, mode, _preferences.getInt) ??
                x52MaxBrightness)
            .clamp(0, x52MaxBrightness)
      : x52MaxBrightness;

  void setX52Brightness(final X52Mode mode, final int brightness) {
    if (!_isInitialized || brightness == x52Brightness(mode)) return;
    _save([
      _preferences.setInt(_x52Key(_inputX52BrightnessKey, mode), brightness),
    ]);
  }

  /// Seconds to keep the MFD lit after a text change in [mode]. Zero keeps
  /// it lit.
  int x52BacklightTimeout(final X52Mode mode) => _isInitialized
      ? (_x52Value(_inputX52BacklightTimeoutKey, mode, _preferences.getInt) ??
                0)
            .clamp(0, x52MaxBacklightTimeout)
      : 0;

  void setX52BacklightTimeout(final X52Mode mode, final int seconds) {
    final value = seconds.clamp(0, x52MaxBacklightTimeout);
    if (!_isInitialized || value == x52BacklightTimeout(mode)) return;
    _save([
      _preferences.setInt(_x52Key(_inputX52BacklightTimeoutKey, mode), value),
    ]);
  }

  /// Whether the ministick of the X52 Pro moves the pointer in [mode], see
  /// `X52Mouse`. Off until the player turns it on.
  bool x52Mouse(final X52Mode mode) =>
      _isInitialized &&
      (_x52Value(_inputX52MouseKey, mode, _preferences.getBool) ?? false);

  /// Whether the pinkie switch of the X52 holds Shift in [mode], and lights
  /// SHIFT on the display, see `X52Display`. Off until the player turns it
  /// on.
  bool x52PinkieShift(final X52Mode mode) =>
      _isInitialized &&
      (_x52Value(_inputX52PinkieShiftKey, mode, _preferences.getBool) ?? false);

  void setX52PinkieShift(final X52Mode mode, final bool enabled) {
    if (!_isInitialized || enabled == x52PinkieShift(mode)) return;
    _save([
      _preferences.setBool(_x52Key(_inputX52PinkieShiftKey, mode), enabled),
    ]);
  }

  /// Whether the left wheel below the display of the X52 switches the
  /// activity in [mode], see `X52Wheels`. Off until the player turns it on.
  bool x52ActivityWheel(final X52Mode mode) =>
      _x52Switch(_inputX52ActivityWheelKey, mode);

  void setX52ActivityWheel(final X52Mode mode, final bool enabled) =>
      _setX52Switch(_inputX52ActivityWheelKey, mode, enabled);

  /// Whether the right wheel below the display of the X52 controls the
  /// overlay in [mode], see `X52Wheels`. Off until the player turns it on.
  bool x52OverlayWheel(final X52Mode mode) =>
      _x52Switch(_inputX52OverlayWheelKey, mode);

  void setX52OverlayWheel(final X52Mode mode, final bool enabled) =>
      _setX52Switch(_inputX52OverlayWheelKey, mode, enabled);

  bool _x52Switch(final String key, final X52Mode mode) =>
      _isInitialized && (_preferences.getBool(_x52Key(key, mode)) ?? false);

  void _setX52Switch(final String key, final X52Mode mode, final bool on) {
    if (!_isInitialized || on == _x52Switch(key, mode)) return;
    _save([_preferences.setBool(_x52Key(key, mode), on)]);
  }

  /// What turning the mode selector of the X52 to [mode] sets in the game,
  /// see `X52ModeActions`. Nothing until the player chooses.
  X52ModeAction x52ModeAction(final X52Mode mode) =>
      (_isInitialized
          ? X52ModeAction.values.asNameMap()[_preferences.getString(
              _x52Key(_inputX52ModeActionKey, mode),
            )]
          : null) ??
      X52ModeAction.none;

  void setX52ModeAction(final X52Mode mode, final X52ModeAction action) {
    if (!_isInitialized || action == x52ModeAction(mode)) return;
    final key = _x52Key(_inputX52ModeActionKey, mode);
    _save([
      action == X52ModeAction.none
          ? _preferences.remove(key)
          : _preferences.setString(key, action.name),
    ]);
  }

  /// Whether a server instance lights the Razer Chroma devices of this
  /// computer, see `DeviceLights`. Off until the player turns it on.
  bool get razerChroma =>
      _isInitialized && (_preferences.getBool(_razerChromaKey) ?? false);

  set razerChroma(final bool enabled) {
    if (!_isInitialized || enabled == razerChroma) return;
    _save([_preferences.setBool(_razerChromaKey, enabled)]);
  }

  /// The Razer devices (`RazerDevice.id`) which E.D.N.A. leaves alone.
  Set<String> get razerChromaOff => _isInitialized
      ? {...?_preferences.getStringList(_razerChromaOffKey)}
      : const {};

  set razerChromaOff(final Set<String> devices) =>
      _saveList(_razerChromaOffKey, devices);

  /// Whether a server instance lights the keyboards with QMK and VIA of this
  /// computer, see `DeviceLights.qmk`. Off until the player turns it on.
  bool get qmkLights =>
      _isInitialized && (_preferences.getBool(_qmkLightsKey) ?? false);

  set qmkLights(final bool enabled) {
    if (!_isInitialized || enabled == qmkLights) return;
    _save([_preferences.setBool(_qmkLightsKey, enabled)]);
  }

  /// The light groups of keyboards (`QmkLights.id`) which E.D.N.A. leaves
  /// alone.
  Set<String> get qmkLightsOff => _isInitialized
      ? {...?_preferences.getStringList(_qmkLightsOffKey)}
      : const {};

  set qmkLightsOff(final Set<String> groups) =>
      _saveList(_qmkLightsOffKey, groups);

  /// Master switch for the Dark Mount.
  bool get darkMount =>
      _isInitialized && (_preferences.getBool(_darkMountKey) ?? false);

  set darkMount(bool enabled) {
    if (!_isInitialized || darkMount == enabled) return;
    _save([_preferences.setBool(_darkMountKey, enabled)]);
  }

  /// Used only when Keyboard.GetLayout is unavailable.
  DarkMountLayout get darkMountLayout {
    final saved = _isInitialized
        ? _preferences.getString(_darkMountLayoutKey)
        : null;
    return DarkMountLayout.values.asNameMap()[saved] ?? DarkMountLayout.us;
  }

  set darkMountLayout(DarkMountLayout layout) {
    if (!_isInitialized || darkMountLayout == layout) return;
    _save([_preferences.setString(_darkMountLayoutKey, layout.name)]);
  }

  /// The eight display keys require a separate opt-in.
  bool get darkMountKeysOn =>
      _isInitialized && (_preferences.getBool(_darkMountKeysOnKey) ?? false);

  set darkMountKeysOn(final bool enabled) {
    if (!_isInitialized || enabled == darkMountKeysOn) return;
    _save([_preferences.setBool(_darkMountKeysOnKey, enabled)]);
  }

  // Reuse the immutable map across status updates and animation frames.
  Map<int, int>? _darkMountColours;

  Map<int, int> get darkMountColours {
    if (!_isInitialized) return darkMountDefaultColours;
    return _darkMountColours ??= Map.unmodifiable({
      ...darkMountDefaultColours,
      if (_readJson(_darkMountColoursKey)
          case final Map<String, Object?> overrides)
        for (final entry in overrides.entries)
          if (int.tryParse(entry.key) case final int id
              when id >= 0 && id < 4096)
            if (entry.value case final int rgb when rgb >= 0 && rgb <= 0xffffff)
              id: rgb,
    });
  }

  void setDarkMountColour(int id, int rgb) {
    if (!_isInitialized ||
        id < 0 ||
        id >= 4096 ||
        rgb < 0 ||
        rgb > 0xffffff ||
        darkMountColours[id] == rgb) {
      return;
    }
    final colours = _darkMountColours = Map.unmodifiable({
      ...darkMountColours,
      id: rgb,
    });
    _save([
      _preferences.setString(
        _darkMountColoursKey,
        jsonEncode({
          for (final entry in colours.entries)
            if (entry.value != darkMountDefaultColours[entry.key])
              '${entry.key}': entry.value,
        }),
      ),
    ]);
  }

  void resetDarkMountColours() {
    if (!_isInitialized) return;
    _darkMountColours = darkMountDefaultColours;
    _save([_preferences.remove(_darkMountColoursKey)]);
  }

  List<int> get darkMountPalette {
    if (_readJson(_darkMountPaletteKey) case final List<Object?> stored) {
      return stored
          .whereType<int>()
          .where((rgb) => rgb >= 0 && rgb <= 0xffffff)
          .toSet()
          .toList();
    }
    return darkMountDefaultPalette;
  }

  set darkMountPalette(List<int> colours) {
    if (!_isInitialized) return;
    _save([_preferences.setString(_darkMountPaletteKey, jsonEncode(colours))]);
  }

  /// What each display key of the Dark Mount shows, left to right, top row
  /// first.
  List<DisplayKeyFunction> get darkMountKeys {
    final names = _isInitialized
        ? _preferences.getStringList(_darkMountKeysKey)
        : null;
    const defaults = DisplayKeyFunction.defaults;
    return [
      for (var i = 0; i < defaults.length; i++)
        names != null && i < names.length
            ? DisplayKeyFunction.byName(names[i]) ?? DisplayKeyFunction.none
            : defaults[i],
    ];
  }

  void setDarkMountKey(final int key, final DisplayKeyFunction function) {
    final keys = darkMountKeys;
    if (!_isInitialized ||
        key < 0 ||
        key >= keys.length ||
        keys[key] == function) {
      return;
    }
    keys[key] = function;
    _save([
      _preferences.setStringList(_darkMountKeysKey, [
        for (final f in keys) f.name,
      ]),
    ]);
  }

  void setX52Mouse(final X52Mode mode, final bool enabled) {
    if (!_isInitialized || enabled == x52Mouse(mode)) return;
    _save([_preferences.setBool(_x52Key(_inputX52MouseKey, mode), enabled)]);
  }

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
