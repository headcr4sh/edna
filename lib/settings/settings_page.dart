import 'package:edna/edastro/edastro_upload.dart' show EdastroUpload;
import 'package:edna/l10n/dates.dart'
    show TimeDisplay, formatDate, formatDateTime;
import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/telemetry/telemetry.dart' show Telemetry;
import 'package:edna/window/overlay_panel.dart'
    show maxOverlayOpacity, minOverlayOpacity;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'dart:async' show unawaited;

import 'package:edna/app_settings.dart';
import 'package:edna/camera/screenshot_converter.dart' show ScreenshotProgress;
import 'package:edna/camera/screenshot_format.dart';
import 'package:edna/colonisation/raven_colonial_sync.dart';
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/emergency/rescue_accounts.dart';
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/app_mode.dart';
import 'package:edna/frontier/frontier_oauth.dart'
    show frontierBuiltInClientId, frontierClientIdOf;
import 'package:edna/commander_match.dart' show CommanderMatch;
import 'package:edna/edsm/edsm_account.dart' show EdsmAccount;
// No catalogue and no journal in a browser, which has no `dart:ffi`.
import 'package:edna/galaxy_map/journal_importer_stub.dart'
    if (dart.library.io) 'package:edna/galaxy_map/journal_importer.dart'
    show lastFullJournalRead, readJournalsAgain;
import 'package:edna/galaxy_map/star_catalogue.dart'
    if (dart.library.js_interop) 'package:edna/galaxy_map/star_catalogue_web.dart'
    show StarCatalogue, StarCatalogueState, StarCatalogueTask;
import 'package:edna/l10n/numbers.dart'
    show formatDecimal, formatDuration, formatNumber;
import 'package:edna/mcp/mcp_server.dart' show McpServer;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:edna/inara/inara.dart' show Inara;
import 'package:edna/inara/inara_topics.dart' show InaraTopic;
import 'package:edna/widgets/elite_loader.dart';
import 'package:edna/widgets/hud_filter_panel.dart' show HudFilterToggle;
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/network/pairing.dart' show serverConnectionIssue;
import 'package:edna/network/service_health.dart' show ExternalService;
import 'package:edna/network/trust.dart' show EdnaTrust, PairedPeer;
import 'package:edna/settings/frontier_account_tile.dart';
// Browsers ask nothing of Frontier, their server does.
import 'package:edna/frontier/visited_stars_stub.dart'
    if (dart.library.io) 'package:edna/frontier/visited_stars.dart'
    show FrontierVisitedStars;
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/network/protocol.dart' show FrontierAuthStatus;
import 'package:edna/settings/headers_dialog.dart';
import 'package:edna/settings/pairing_dialogs.dart';
import 'package:edna/settings/x52_info.dart' show X52InfoButton;
import 'package:edna/settings/x52_lights_editor.dart' show X52ModePages;
import 'package:edna/edsm/edsm_journal_upload.dart' show EdsmJournalUpload;
import 'package:edna/eddn/eddn_upload.dart' show EddnUpload;
import 'package:material_ui/material_ui.dart';
import 'package:edna/help/third_party.dart' show ThirdPartyCredit, dataServices;
import 'package:edna/input/x52_display.dart'
    show X52Display, X52Status, x52UdevRule;
import 'package:edna/input/device_lights.dart'
    show DeviceLights, LightDevice, LightStatus;
import 'package:edna/input/qmk_via.dart' show QmkLights;
import 'package:edna/input/dark_mount.dart' show DarkMountKeys, DarkMountStatus;
import 'package:edna/input/dark_mount_layout.dart';
import 'package:edna/settings/dark_mount_lights_editor.dart';
import 'package:edna/settings/dark_mount_preview.dart';
import 'package:edna/settings/preference_widgets.dart';
import 'package:edna/widgets/hud_navigation.dart' show HudTab, HudTabBar;
import 'package:edna/inara/inara_api.dart' show inaraBuiltInGenericApiKey;
import 'package:edna/secrets/secrets.dart' show Secrets;
import 'package:edna/theme/hud_fx.dart' show HudAppBar;
import 'package:edna/theme/hud_colors.dart'
    show HudColorMatrix, HudColors, HudScheme;
import 'package:edna/widgets/hud_row.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:edna/window/game_overlay.dart';

import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;

import '../player_journal/player_journal.dart' show PlayerJournal;

/// Parses a manually entered server address - `hostname`, `ip` or
/// `hostname:port` - into its parts. Without an entered port the well-known
/// E.D.N.A. port is used.
///
/// shortcut: an unbracketed IPv6 literal is misread as host:port, wrap it in
/// brackets if that ever matters
(String, int) parseServerAddress(final String input) {
  final value = input.trim();
  final colon = value.lastIndexOf(':');
  final port = colon == -1 ? null : int.tryParse(value.substring(colon + 1));
  return port == null
      ? (value, ednaPreferredPort)
      : (value.substring(0, colon), port);
}

/// Where a developer registers an application, and gets a client id, with
/// Frontier (Frontier account needed).
final Uri _frontierSignup = Uri.https(
  'auth.frontierstore.net',
  '/client/signup',
);

/// The sizes of the log database offered, in MB: from 100 MB, the least,
/// to 1 GB, the most (see `EdnaAppSettings.logMaxMegabytes`).
const List<int> logSizeChoices = [100, 200, 300, 500, 750, 1000];

/// The pairing of a browser with the server which delivered the page, see
/// `WebClientConnection`: a browser knows no other server, and is no
/// [EdnaTrust] device.
abstract interface class BrowserPairing implements Listenable {
  /// What this browser is called to the server.
  String get deviceName;
  Future<void> rename(String name);

  /// Forgets the pairing in this browser and asks for the code again.
  Future<void> forget();
}

class SettingsPage extends StatefulWidget {
  final VoidCallback? onReset;

  /// Set in the web client: the device is this browser, see [BrowserPairing].
  final BrowserPairing? browser;
  const SettingsPage({super.key, this.onReset, this.browser});

  @override
  State<StatefulWidget> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// When every journal was last read in full, see [lastFullJournalRead].
  Future<DateTime?>? _lastFullRead;

  final _settings = EdnaAppSettings();
  final _playerJournal = PlayerJournal();

  /// The page shown of the hardware category: X52, Razer Chroma, QMK or be quiet!
  int _hardwareTab = 0;

  /// Whether Razer devices are lit through Synapse, see `RazerChromaSdk`.
  static bool get _windows => defaultTargetPlatform == TargetPlatform.windows;

  /// What the current operation mode does, in one line.
  String _modeDescription(final EdnaAppMode mode) {
    switch (mode) {
      case EdnaAppMode.server:
        return tr('Reads the journal and presses keys in Elite Dangerous');
      case EdnaAppMode.client:
        return tr(
          'Shows the journal of the server and sends key presses to it',
        );
    }
  }

  /// The credit of the service at [host], see `dataServices`.
  static ThirdPartyCredit _credit(final String host) =>
      dataServices.firstWhere((final c) => c.url?.contains(host) ?? false);

  @override
  Widget build(final BuildContext context) {
    final server = _settings.mode == EdnaAppMode.server;
    return Scaffold(
      appBar: HudAppBar(
        child: AppBar(
          title: Text(tr('Preferences').toUpperCase()),
        ),
      ),
      body: PreferenceConsole(
        // What there is to configure depends on the mode: a new console when
        // it changes, starting on the first category again.
        key: ValueKey(_settings.mode),
        categories: [
          PreferenceCategory(
            id: 'general',
            icon: Icons.tune,
            title: tr('General'),
            subtitle: tr('Language, Mode & Display'),
            explanation: tr(
              'How E.D.N.A. looks, which language it speaks, what it does on '
              'this device and where it finds the journal of the game.',
            ),
            build: _generalPanels,
          ),
          // Pairing: what this device is called to the others, and the
          // servers (in client mode) or clients (in server mode) it trusts.
          PreferenceCategory(
            id: 'devices',
            icon: Icons.devices_outlined,
            title: tr('Devices'),
            subtitle: tr('Pairing & Trust'),
            explanation: tr(
              'E.D.N.A. runs next to the game and shows it on your other '
              'devices: phones, tablets, browsers. Devices are paired once '
              'and then trust each other by their certificates - nothing '
              'unknown gets in.',
            ),
            build: _devicePanels,
          ),
          if (GameOverlay.supported)
            PreferenceCategory(
              id: 'overlay',
              icon: Icons.crop_free,
              title: tr('Overlay'),
              subtitle: tr('In-game HUD'),
              explanation: tr('Shows a HUD over the Elite Dangerous window.'),
              build: () => [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    tr(
                      'Set Elite Dangerous to Borderless mode to use the '
                      'overlay. Exclusive fullscreen hides the HUD.',
                    ),
                    style: TextStyle(color: EdnaTheme.textMediumEmphasis),
                  ),
                ),
                _SettingTile(
                  title: tr('Enable overlay'),
                  trailing: HudToggle(
                    key: const ValueKey('game-overlay-enabled'),
                    semanticLabel: tr('Enable overlay'),
                    value: _settings.gameOverlay,
                    onChanged: (value) =>
                        setState(() => _settings.gameOverlay = value),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: _settings.overlayAppearance,
                  builder: (_, appearance, _) => Column(
                    children: [
                      _overlaySlider(
                        id: 'horizontal-visor-curvature',
                        title: tr('Horizontal visor curvature'),
                        value: appearance.horizontalCurvature,
                        onChanged: (value) =>
                            _settings.previewOverlayAppearance(
                              horizontalCurvature: value,
                            ),
                      ),
                      _overlaySlider(
                        id: 'vertical-visor-curvature',
                        title: tr('Vertical visor curvature'),
                        value: appearance.verticalCurvature,
                        onChanged: (value) => _settings
                            .previewOverlayAppearance(verticalCurvature: value),
                      ),
                      _overlaySlider(
                        id: 'background-opacity',
                        title: tr('Background opacity'),
                        value: appearance.backgroundOpacity,
                        min: minOverlayOpacity,
                        max: maxOverlayOpacity,
                        onChanged: (value) => _settings
                            .previewOverlayAppearance(backgroundOpacity: value),
                      ),
                    ],
                  ),
                ),
                _SettingTile(
                  title: tr('Debug').toUpperCase(),
                  trailing: HudToggle(
                    key: const ValueKey('game-overlay-debug'),
                    semanticLabel: tr('Debug'),
                    value: _settings.gameOverlayDebug,
                    onChanged: (value) =>
                        setState(() => _settings.gameOverlayDebug = value),
                  ),
                ),
              ],
            ),
          // Devices next to the game: only the server runs there.
          if (server)
            PreferenceCategory(
              id: 'hardware',
              icon: Icons.sports_esports_outlined,
              title: tr('Hardware'),
              subtitle: tr('HOTAS & Lighting'),
              explanation: tr(
                'Connect a Logitech X52 Pro or a be quiet! Dark Mount, or '
                'set up lighting for Razer devices and QMK keyboards.',
              ),
              body: _hardwarePages,
            ),
          if (server)
            PreferenceCategory(
              id: 'camera',
              icon: Icons.photo_camera_outlined,
              title: tr('Camera Suite'),
              subtitle: tr('Screenshot conversion'),
              explanation: tr(
                'E.D.N.A. names converted screenshots using the capture date, time '
                'and body or system name. It skips files that already exist.',
              ),
              build: _cameraPanels,
            ),
          // Only a server instance logs in and out of Frontier; other
          // instances just show how it went in the status and information
          // dialog.
          if (server)
            PreferenceCategory(
              id: 'frontier',
              icon: Icons.verified_user_outlined,
              title: tr('Frontier'),
              subtitle: tr('Account & Companion API'),
              explanation: tr(
                'The login at Frontier tells E.D.N.A. who you are and lets it '
                'ask the Companion API for your fleet, your carrier and the '
                'market you are docked at. You log in on the website of '
                'Frontier; E.D.N.A. never sees your password.',
              ),
              credits: [_credit('elitedangerous.com')],
              build: _frontierPanels,
            ),
          if (server)
            PreferenceCategory(
              id: 'inara',
              icon: Icons.hub_outlined,
              title: 'Inara',
              subtitle: EdnaAppSettings.communityUploads
                  ? tr('Profile & Commander Log')
                  : tr('Inara Profile'),
              explanation: !EdnaAppSettings.communityUploads
                  ? tr('Look up commander profiles with your Inara API key.')
                  : tr(
                      'Inara is the companion website of many commanders: profiles, '
                      'squadrons, engineers and markets. With your API key '
                      'E.D.N.A. shows your profile and can keep your log there up '
                      'to date.',
                    ),
              credits: [_credit('inara.cz')],
              build: _inaraPanels,
            ),
          // Only a server instance reads the journal and knows its commander,
          // the one an EDSM key has to belong to, see `EdsmAccount`.
          if (server && EdnaAppSettings.communityUploads)
            PreferenceCategory(
              id: 'edsm',
              icon: Icons.public,
              title: 'EDSM',
              subtitle: tr('Star Map & Travel Log'),
              explanation: tr(
                'The Elite Dangerous Star Map knows the systems commanders '
                'have visited. E.D.N.A. shows its data without a key; with '
                'yours it can keep your travel log there.',
              ),
              credits: [_credit('edsm.net')],
              build: _edsmPanels,
            ),
          if (server && EdnaAppSettings.communityUploads)
            PreferenceCategory(
              id: 'ravencolonial',
              icon: Icons.construction_outlined,
              title: ExternalService.ravenColonial.label,
              subtitle: tr('Construction Sync'),
              explanation: tr(
                'Sends live material requirements and deliveries for '
                'linked projects. Use one Raven Colonial uploader per '
                'commander to avoid counting deliveries twice.',
              ),
              credits: [_credit('ravencolonial.com')],
              build: _ravenColonialPanels,
            ),
          if (server)
            PreferenceCategory(
              id: 'spansh',
              icon: Icons.scatter_plot_outlined,
              title: ExternalService.spansh.label,
              subtitle: tr('Star catalogue'),
              explanation: tr(
                'Spansh provides system positions and main star types for '
                'the Galaxy Map. The local catalogue lets you search offline.',
              ),
              credits: [_credit('spansh.co.uk/dumps')],
              build: _spanshPanels,
            ),
          // Only a server instance reads the journal: it is the one which
          // sends to EDDN, see `EddnUpload`.
          if (server && EdnaAppSettings.communityUploads)
            PreferenceCategory(
              id: 'eddn',
              icon: Icons.share_outlined,
              title: 'EDDN',
              subtitle: tr('Share With the Community'),
              explanation: tr(
                'The Elite Dangerous Data Network passes what commanders find '
                'on to the tools of the community. Sharing is anonymous and '
                'keeps markets, systems and routes up to date for everyone.',
              ),
              credits: [_credit('EDCD/EDDN')],
              build: _eddnPanels,
            ),
          // Only a server instance talks to EDCAS, see `DirectFetchers`.
          if (server)
            PreferenceCategory(
              id: 'edcas',
              icon: Icons.schedule,
              title: 'EDCAS',
              subtitle: tr('BGS Ticks'),
              explanation: tr(
                'EDCAS is a galaxy database built from the journals of '
                'commanders and from EDDN. It detects when the background '
                'simulation of each system ticks, and estimates the next '
                'tick.',
              ),
              credits: [_credit('edcas.de')],
              build: _edcasPanels,
            ),
          // Only a server instance talks to EDAstro, see `DirectFetchers` and
          // `EdastroUpload`.
          if (server)
            PreferenceCategory(
              id: 'edastro',
              icon: Icons.travel_explore,
              title: 'EDAstro',
              subtitle: tr('Exploration Catalog'),
              explanation: tr(
                'EDAstro by CMDR Orvidius collects what explorers find: the '
                'Galactic Exploration Catalog of remarkable places, codex '
                'entries and organisms in each system.',
              ),
              credits: [_credit('edastro.com')],
              build: _edastroPanels,
            ),
          // Only a server instance knows the game first hand: it is the one
          // AI assistants ask, see `McpServer`.
          if (server)
            PreferenceCategory(
              id: 'ai',
              icon: Icons.smart_toy_outlined,
              title: tr('AI'),
              subtitle: tr('Model Context Protocol'),
              explanation: tr(
                'Lets an AI assistant on this computer, such as Claude, read '
                'what E.D.N.A. knows about your game through the Model '
                'Context Protocol (MCP). It can only read: it presses no keys '
                'and changes nothing. Off until you switch it on.',
              ),
              build: _aiPanels,
            ),
          // Only a server instance sends telemetry, see `Telemetry`.
          if (server)
            PreferenceCategory(
              id: 'telemetry',
              icon: Icons.insights,
              title: tr('Telemetry'),
              subtitle: 'OpenTelemetry',
              explanation: tr(
                'For those who watch their computers with OpenTelemetry: '
                'E.D.N.A. sends its log and its state to your collector, '
                'next to everything else you watch there. Nothing goes to the '
                'developers of E.D.N.A. or to anyone else. Off until you '
                'switch it on.',
              ),
              credits: const [
                ThirdPartyCredit(
                  name: 'OpenTelemetry',
                  author: 'The OpenTelemetry Authors (CNCF)',
                  license: 'OTLP, Apache-2.0',
                  url: 'https://opentelemetry.io',
                ),
              ],
              build: _telemetryPanels,
            ),
          // Every device keeps its own: whichever the player would call for
          // help from.
          PreferenceCategory(
            id: 'emergency',
            icon: Icons.sos,
            title: tr('Emergency'),
            subtitle: tr('Fuel Rats & Hull Seals'),
            explanation: tr(
              'Volunteers who come to your aid: the Fuel Rats bring fuel when '
              'your tank runs dry, the Hull Seals repair hulls. Set up your '
              'accounts here to call them quickly.',
            ),
            credits: [_credit('fuelrats.com'), _credit('hullseals.space')],
            build: () => [
              _rescueSection(fuelRatsNetwork, 'The Fuel Rats'),
              _rescueSection(hullSealsNetwork, 'The Hull Seals'),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _generalPanels() {
    // Modes this device can actually run: more than one only on desktop,
    // where the mode can be chosen. Otherwise the picker would be a dead
    // control.
    final selectableModes = EdnaAppMode.values
        .where((final EdnaAppMode mode) => mode.isSupportedOnCurrentPlatform)
        .toList();

    // Determine string names of UI locales to make language more readable.
    String getDisplayLanguage(final Locale locale) {
      if (locale.languageCode == 'en') return 'English';
      if (locale.languageCode == 'de') return 'Deutsch';
      if (locale.languageCode == 'fr') return 'Français';
      if (locale.languageCode == 'es') return 'Español';
      if (locale.languageCode == 'it') return 'Italiano';
      return locale.languageCode.toUpperCase();
    }

    return [
      PreferenceGroup(
        title: tr('Appearance'),
        children: [
          _SettingTile(
            leading: const Icon(Icons.language_outlined),
            title: tr('Language'),
            description: Text(tr('Choose the app display language')),
            // Wide enough for "Device settings (…)" in every language.
            trailingWidth: 280,
            // The language code chosen, '' to follow the device.
            trailing: _PreferenceDropdown<String>(
              key: const ValueKey('language-dropdown'),
              value: _settings.locale?.languageCode ?? '',
              onChanged: (final String? code) {
                if (code == null) return;
                setState(
                  () => _settings.locale = code.isEmpty ? null : Locale(code),
                );
              },
              items: [
                DropdownMenuItem<String>(
                  value: '',
                  child: Text(
                    tr('Device settings ({language})', {
                      'language': getDisplayLanguage(deviceLocale()),
                    }),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final locale in AppLocalizations.supportedLocales)
                  DropdownMenuItem<String>(
                    value: locale.languageCode,
                    child: Text(getDisplayLanguage(locale)),
                  ),
              ],
            ),
          ),
          _SettingTile(
            leading: const Icon(Icons.schedule),
            title: tr('Dates and times'),
            description: Text(
              tr(
                'Local time, or the game\'s: UTC, in the year of the game '
                '(3312 for 2026).',
              ),
            ),
            trailing: _PreferenceDropdown<TimeDisplay>(
              key: const ValueKey('prefs-time-display'),
              value: _settings.timeDisplay,
              onChanged: (final TimeDisplay? value) {
                if (value != null) {
                  setState(() => _settings.timeDisplay = value);
                }
              },
              items: [
                DropdownMenuItem(
                  value: TimeDisplay.local,
                  child: Text(tr('Local time')),
                ),
                DropdownMenuItem(
                  value: TimeDisplay.game,
                  child: Text(tr('Game time')),
                ),
              ],
            ),
          ),
          // Only a server chooses the colours; its clients show them.
          if (_settings.mode == EdnaAppMode.server)
            _SettingTile(
              leading: const Icon(Icons.palette_outlined),
              title: tr('Colours'),
              description: Text(
                tr(
                  'The colours of the HUD as set in the game, or one of '
                  'your own. Your other devices show the same.',
                ),
              ),
              // "As in the game", with its colour and the arrow, needs
              // about 270 px in the font of the HUD.
              trailingWidth: 280,
              trailing: _PreferenceDropdown<HudScheme>(
                key: const ValueKey('prefs-hud-scheme'),
                value: _settings.hudScheme,
                onChanged: (final HudScheme? value) {
                  if (value != null) {
                    setState(() => _settings.hudScheme = value);
                  }
                },
                items: [
                  for (final scheme in hudSchemesInOrder())
                    DropdownMenuItem(
                      value: scheme,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color:
                                  scheme.color ??
                                  HudColors().matrix.apply(
                                    HudColorMatrix.defaultHud,
                                  ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              hudSchemeName(scheme),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            )
          else
            _SettingTile(
              leading: const Icon(Icons.palette_outlined),
              title: tr('Colours'),
              value: hudSchemeName(HudColors().scheme),
              description: Text(
                tr('Chosen on the E.D.N.A. server this device is paired with.'),
              ),
            ),
          _SettingTile(
            leading: const Icon(Icons.blur_linear),
            title: tr('Orrery anti-aliasing'),
            trailing: _PreferenceDropdown<OrreryAA>(
              value: _settings.orreryAA,
              onChanged: (mode) {
                if (mode != null) setState(() => _settings.orreryAA = mode);
              },
              items: [
                for (final mode in OrreryAA.values)
                  DropdownMenuItem(
                    value: mode,
                    child: Text(switch (mode) {
                      OrreryAA.auto => tr('Automatic'),
                      OrreryAA.none => tr('Off'),
                      OrreryAA.msaa => '4× MSAA',
                      _ => mode.name.toUpperCase(),
                    }),
                  ),
              ],
            ),
          ),
          _SettingTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: tr('HUD Effects'),
            description: Text(
              tr(
                'Adds glow to the HUD and animates the backdrop and page transitions.',
              ),
            ),
            trailing: HudToggle(
              value: _settings.hudEffects,
              onChanged: (final bool enabled) => setState(() {
                _settings.hudEffects = enabled;
              }),
            ),
          ),
          _SettingTile(
            leading: const Icon(Icons.blur_linear),
            title: tr('Scan lines and running light'),
            description: Text(
              tr(
                'Scan lines over the backdrop, light running along the rules '
                'and the planets of the logo moving. Only with HUD Effects on.',
              ),
            ),
            trailing: HudToggle(
              key: const ValueKey('hud-ambient'),
              value: _settings.hudEffects && _settings.hudAmbient,
              onChanged: _settings.hudEffects
                  ? (final bool enabled) => setState(() {
                      _settings.hudAmbient = enabled;
                    })
                  : null,
            ),
          ),
        ],
      ),
      // Browsers keep their log in memory, see `LogStore`.
      if (!kIsWeb)
        PreferenceGroup(
          title: tr('Diagnostics'),
          children: [
            _SettingTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: tr('Log size'),
              description: Text(
                tr(
                  'How large the log of the debug page (Info > Debug) '
                  'may grow on disk. Once it is close to full, the oldest '
                  'entries make room.',
                ),
              ),
              trailing: _PreferenceDropdown<int>(
                key: const ValueKey('log-size'),
                value: _settings.logMaxMegabytes,
                onChanged: (final int? megabytes) {
                  if (megabytes != null) {
                    setState(() => _settings.logMaxMegabytes = megabytes);
                  }
                },
                items: [
                  for (final mb in {
                    ...logSizeChoices,
                    // A size set outside of the choices stays shown.
                    _settings.logMaxMegabytes,
                  }.toList()..sort())
                    DropdownMenuItem<int>(
                      value: mb,
                      child: Text(
                        mb >= 1000
                            ? tr('{n} GB', {
                                'n': mb % 1000 == 0 ? mb ~/ 1000 : mb / 1000,
                              })
                            : tr('{n} MB', {'n': mb}),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      PreferenceGroup(
        title: tr('Behavior'),
        children: [
          if (selectableModes.length > 1)
            _SettingTile(
              leading: const Icon(Icons.settings_suggest_outlined),
              title: tr('Operation Mode'),
              description: Text(_modeDescription(_settings.mode)),
              // The name of a mode does not always fit into the dropdown.
              trailingTooltip: _settings.mode.displayName(context),
              trailing: _PreferenceDropdown<EdnaAppMode>(
                value: _settings.mode,
                onChanged: (final EdnaAppMode? newMode) {
                  if (newMode != null) {
                    setState(() => _settings.mode = newMode);
                    widget.onReset?.call();
                  }
                },
                // Only desktop builds can run a server, so only they offer it.
                items: selectableModes
                    .map<DropdownMenuItem<EdnaAppMode>>(
                      (final EdnaAppMode value) =>
                          DropdownMenuItem<EdnaAppMode>(
                            value: value,
                            child: Text(
                              value.displayName(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                    )
                    .toList(),
              ),
            ),
          // A client reads the journal of the server, not of this machine.
          if (_settings.mode != EdnaAppMode.client)
            _SettingTile(
              leading: const Icon(Icons.folder_outlined),
              title: tr('Player Journal Location'),
              value: _settings.journalDirOverride?.isNotEmpty == true
                  ? _settings.journalDirOverride!
                  : PlayerJournal.localJournalPath()?.path ?? tr('Not found'),
              description: _journalStatus(context),
              onTap: () => _showJournalDirectoryDialog(context),
            ),
          // Only the instance reading the journal keeps what it learns from
          // it, in galaxy.db; see doc/galaxy-scans.md.
          if (_settings.mode != EdnaAppMode.client)
            _SettingTile(
              key: const ValueKey('journal-read-again'),
              leading: const Icon(Icons.restart_alt),
              title: tr('Read all journals again'),
              description: FutureBuilder(
                future: _lastFullRead ??= lastFullJournalRead(),
                builder: (context, last) => Text(
                  [
                    tr(
                      'Reads every journal again from the first one, for '
                      'what E.D.N.A. has learned to find in them since. '
                      'What it has kept stays.',
                    ),
                    if (last.data case final at?)
                      tr('Last read in full on {date}.', {
                        'date': formatDateTime(at),
                      }),
                  ].join('\n'),
                ),
              ),
              onTap: () async {
                await readJournalsAgain(context);
                if (mounted) setState(() => _lastFullRead = null);
              },
            ),
        ],
      ),
    ];
  }

  List<Widget> _devicePanels() => [
    if (widget.browser case final browser?)
      PreferenceGroup(
        title: tr('This Browser'),
        children: [
          ListenableBuilder(
            listenable: browser,
            builder: (final context, _) => _SettingTile(
              leading: const Icon(Icons.badge_outlined),
              title: tr('Name of this browser'),
              value: browser.deviceName,
              description: Text(
                tr('How this browser is shown on the E.D.N.A. server.'),
              ),
              onTap: () => _showTextDialog(
                title: tr('Name of this browser'),
                hint: tr('Name of this browser'),
                value: browser.deviceName,
                save: (final name) => unawaited(browser.rename(name)),
              ),
            ),
          ),
          _SettingTile(
            key: const ValueKey('forget-pairing'),
            leading: const Icon(Icons.link_off),
            title: tr('Forget this pairing'),
            description: Text(
              tr(
                'Asks for a pairing code again. The server lists this '
                'browser until it is unpaired there.',
              ),
            ),
            onTap: () {
              Navigator.pop(context);
              unawaited(browser.forget());
            },
          ),
        ],
      )
    else ...[
      PreferenceGroup(
        title: tr('This Device'),
        children: [
          ListenableBuilder(
            listenable: EdnaTrust(),
            builder: (final context, _) => _SettingTile(
              leading: const Icon(Icons.badge_outlined),
              title: tr('Device Name'),
              value:
                  EdnaTrust().deviceName +
                  (EdnaTrust().hasChosenName ? '' : tr(' (default)')),
              description: Text(
                tr(
                  'How this device is shown on the devices it is paired '
                  'with. Leave empty to use the name of the device.',
                ),
              ),
              onTap: () => _showTextDialog(
                title: tr('Device Name'),
                hint: tr('Name of this device'),
                value: EdnaTrust().hasChosenName ? EdnaTrust().deviceName : '',
                save: (final name) => unawaited(EdnaTrust().renameDevice(name)),
              ),
            ),
          ),
        ],
      ),
      if (_settings.mode == EdnaAppMode.client)
        PreferenceGroup(
          title: tr('Paired Devices'),
          children: [
            ListenableBuilder(
              listenable: serverConnectionIssue,
              builder: (final context, _) => _SettingTile(
                leading: const Icon(Icons.wifi_find_outlined),
                title: tr('E.D.N.A Servers'),
                description: Text(
                  serverConnectionIssue.value ??
                      tr(
                        'Servers are paired once and then trusted by '
                        'their certificate. Tap a server to use it.',
                      ),
                ),
              ),
            ),
            PairedServersList(
              selectedId: _settings.serverId,
              onSelected: _selectServer,
            ),
          ],
        ),
      if (_settings.mode == EdnaAppMode.server)
        PreferenceGroup(
          title: tr('Paired Devices'),
          children: [
            _SettingTile(
              leading: const Icon(Icons.devices_outlined),
              title: tr('Clients'),
              description: Text(
                tr('Only paired devices can connect to this server.'),
              ),
            ),
            const PairedClientsList(),
          ],
        ),
    ],
  ];

  List<Widget> _frontierPanels() => [
    const _NoCredentialStore(),
    PreferenceGroup(
      title: tr('Frontier Account'),
      children: [FrontierAccountTile()],
    ),
    // Only the instance reading the journal keeps the visited systems.
    if (_settings.mode != EdnaAppMode.client)
      PreferenceGroup(
        title: tr('Visited Systems'),
        children: const [_FrontierVisitedSystems()],
      ),
    // A build of the pipeline has a client id of its own and nothing to set
    // up; a developer's build asks for one.
    if (frontierBuiltInClientId == null)
      PreferenceGroup(
        title: tr('Frontier Login'),
        children: [
          _SettingTile(
            key: const ValueKey('frontier-client-id'),
            leading: const Icon(Icons.verified_user_outlined),
            title: tr('Client Id'),
            value:
                frontierClientIdOf(_settings.frontierClientId) ??
                tr('Needed to log in'),
            description: Text(
              tr(
                'This build of E.D.N.A. has no Frontier client id of its '
                'own. Register an application at Frontier with the redirect '
                'URIs {https} and {app}, and enter the client id it was '
                'given.',
                {
                  'https':
                      'https://localhost:7500/oauth/callback … '
                      'https://localhost:7510/oauth/callback',
                  'app': 'edna://oauth/callback',
                },
              ),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.open_in_new),
              onPressed: () => unawaited(openLink(_frontierSignup)),
            ),
            trailingTooltip: tr('Register at Frontier'),
            onTap: () => _showTextDialog(
              title: tr('Frontier Client Id'),
              hint: 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
              value: _settings.frontierClientId,
              problem: (final String value) =>
                  value.isEmpty || frontierClientIdOf(value) != null
                  ? null
                  : tr(
                      'A client id is a UUID: 32 hex digits in groups of '
                      '8-4-4-4-12.',
                    ),
              save: (final String value) => _settings.frontierClientId = value,
            ),
          ),
        ],
      ),
  ];

  List<Widget> _inaraPanels() => [
    const _NoCredentialStore(),
    PreferenceGroup(
      title: tr('Account'),
      children: [
        _SettingTile(
          leading: const Icon(Icons.key_outlined),
          title: tr('API Key'),
          value: _settings.inaraApiKey?.isNotEmpty == true
              ? tr('Configured')
              : tr('Not configured'),
          description: Text(
            !EdnaAppSettings.communityUploads
                ? tr('Key from your account page at inara.cz')
                : tr(
                    'inara.cz hands out an API key on the account page '
                    'there. E.D.N.A. asks and reports with that key - it has '
                    'nothing to do with the Frontier login. Without a '
                    'key nothing is fetched and nothing is sent.',
                  ),
          ),
          onTap: () => _showTextDialog(
            title: tr('Inara API Key'),
            hint: tr('Key from your account page at inara.cz'),
            value: _settings.inaraApiKey,
            obscure: true,
            save: (final String value) {
              _settings.inaraApiKey = value;
              unawaited(Inara().refreshProfile());
            },
          ),
        ),
        ListenableBuilder(
          listenable: Inara(),
          builder: (final BuildContext context, final Widget? _) => _SettingTile(
            leading: _matchIcon(Inara().commanderMatch),
            title: tr('Inara Profile'),
            value:
                Inara().profile ?? Inara().profileError ?? tr('Not asked yet'),
            description: !EdnaAppSettings.communityUploads
                ? null
                : _MatchNote(
                    match: Inara().commanderMatch,
                    text: Inara().commanderMatch.describe(
                      'Inara',
                      journal: Inara().commanderName,
                      account: Inara().accountCommander,
                    ),
                    hint: tr(
                      'The account the key belongs to. Its commander '
                      'has to be the one of the journal, or nothing '
                      'is sent. Inara is asked while sending is on, or when tapped here; an answer is kept for eight hours.',
                    ),
                  ),
            onTap: () => unawaited(Inara().refreshProfile()),
          ),
        ),
      ],
    ),
    if (EdnaAppSettings.communityUploads)
      PreferenceGroup(
        title: tr('Sharing'),
        children: [
          _SettingTile(
            leading: const Icon(Icons.upload_outlined),
            title: tr('Send Data to Inara'),
            description: Text(
              tr(
                'Hands what the journal tells about your commander over to '
                'inara.cz, as far as you choose below, in batches of at most '
                'one request per minute. Off until you say otherwise.',
              ),
            ),
            // Without a key nothing may go to Inara: the switch stays off and
            // cannot be turned on.
            trailing: HudToggle(
              key: const ValueKey('inara-send'),
              value: _settings.inaraSendData,
              onChanged: _settings.inaraApiKey?.isNotEmpty == true
                  ? (final bool enabled) => setState(() {
                      _settings.inaraSendData = enabled;
                    })
                  : null,
            ),
          ),
          _InaraTopics(
            off: _settings.inaraTopicsOff,
            enabled: _settings.inaraSendData,
            onChanged: (final Set<InaraTopic> off) =>
                setState(() => _settings.inaraTopicsOff = off),
          ),
        ],
      ),
    // A build of the pipeline has a generic key of its own and nothing to
    // set up; a developer's build may be given one.
    if (inaraBuiltInGenericApiKey == null)
      PreferenceGroup(
        title: tr('Inara Application'),
        children: [
          _SettingTile(
            key: const ValueKey('inara-application-key'),
            leading: const Icon(Icons.developer_mode_outlined),
            title: tr('Application Key'),
            value: _settings.inaraApplicationKey?.isNotEmpty == true
                ? tr('Configured')
                : tr('Not configured'),
            description: Text(
              tr(
                'This build of E.D.N.A. has no generic Inara key of its own. '
                'Inara hands one out to applications for read-only '
                'questions; it is never used to send anything.',
              ),
            ),
            onTap: () => _showTextDialog(
              title: tr('Inara Application Key'),
              hint: tr('Generic key Inara gave the application'),
              value: _settings.inaraApplicationKey,
              save: (final String value) =>
                  _settings.inaraApplicationKey = value,
            ),
          ),
        ],
      ),
  ];

  List<Widget> _edsmPanels() => [
    const _NoCredentialStore(),
    PreferenceGroup(
      title: tr('Account'),
      children: [
        _SettingTile(
          leading: const Icon(Icons.key_outlined),
          title: tr('API Key'),
          value: _settings.edsmApiKey?.isNotEmpty == true
              ? tr('Configured')
              : tr('Not configured'),
          description: Text(
            tr(
              'edsm.net hands out an API key on its settings page. '
              'E.D.N.A. uses it only once EDSM confirmed it belongs '
              'to the commander of the journal. System data of EDSM '
              'is shown without a key, too.',
            ),
          ),
          onTap: () => _showTextDialog(
            title: tr('EDSM API Key'),
            hint: tr('Key from www.edsm.net/en/settings/api'),
            value: _settings.edsmApiKey,
            obscure: true,
            save: (final String value) => _settings.edsmApiKey = value,
          ),
        ),
        ListenableBuilder(
          listenable: EdsmAccount.instance,
          builder: (final BuildContext context, final Widget? _) {
            final account = EdsmAccount.instance;
            return _SettingTile(
              leading: _matchIcon(account.state),
              title: tr('EDSM Commander'),
              description: _MatchNote(
                match: account.state,
                text: account.state.describe(
                  'EDSM',
                  journal: account.commander,
                ),
                hint: tr(
                  'Whether the key belongs to the commander of the '
                  'journal. Tap to ask EDSM again.',
                ),
              ),
              onTap: () => unawaited(account.recheck()),
            );
          },
        ),
      ],
    ),
    PreferenceGroup(
      title: tr('Sharing'),
      children: [
        ListenableBuilder(
          listenable: EdsmJournalUpload.instance,
          builder: (final BuildContext context, final Widget? _) {
            final upload = EdsmJournalUpload.instance.status;
            return _SettingTile(
              leading: const Icon(Icons.route_outlined),
              title: tr('Send Journal to EDSM'),
              value: upload.enabled
                  ? tr('{queued} waiting, {sent} sent', {
                      'queued': upload.queued,
                      'sent': upload.sent,
                    })
                  : null,
              description: Text(
                tr(
                  'Hands the journal over to your travel log at '
                  'edsm.net: jumps, dockings, scans, missions and '
                  'the rest EDSM takes - without chat and what '
                  'EDSM does not want. Only events from after you '
                  'switch this on, none of a beta of the game, and '
                  'only once EDSM confirmed the key is the one of '
                  'the commander of the journal. Off until you say '
                  'otherwise.',
                ),
              ),
              trailing: HudToggle(
                key: const ValueKey('edsm-send'),
                value: _settings.edsmSendData,
                // Without a key nothing may go to EDSM.
                onChanged: _settings.edsmApiKey?.isNotEmpty == true
                    ? (final bool enabled) => setState(() {
                        _settings.edsmSendData = enabled;
                      })
                    : null,
              ),
            );
          },
        ),
      ],
    ),
  ];

  List<Widget> _ravenColonialPanels() => [
    const _NoCredentialStore(),
    PreferenceGroup(
      title: tr('Account'),
      children: [
        _SettingTile(
          leading: const Icon(Icons.key_outlined),
          title: tr('API Key'),
          value: _settings.ravenApiKey == null
              ? tr('Not configured')
              : tr('Configured'),
          onTap: () => _showTextDialog(
            title: tr('Raven Colonial API Key'),
            hint: tr('Key from your Raven Colonial account settings'),
            value: _settings.ravenApiKey,
            obscure: true,
            save: (value) => _settings.ravenApiKey = value,
          ),
        ),
      ],
    ),
    PreferenceGroup(
      title: tr('Sharing'),
      children: [
        ListenableBuilder(
          listenable: RavenColonialSync.instance,
          builder: (_, _) {
            final sync = RavenColonialSync.instance;
            final match = sync.match;
            return _SettingTile(
              leading: const Icon(Icons.upload_outlined),
              title: tr('Sync Construction Sites'),
              value: !_settings.ravenSync
                  ? null
                  : switch (sync.result) {
                      RavenSyncResult.idle => null,
                      RavenSyncResult.waiting => tr('Waiting to sync'),
                      RavenSyncResult.sent => tr('Update sent'),
                      RavenSyncResult.failed => tr('Update failed'),
                    },
              description:
                  _settings.ravenSync && match != CommanderMatch.checking
                  ? Text(
                      match.describe(
                        'Raven Colonial',
                        journal: sync.commander,
                        account: sync.account,
                      ),
                    )
                  : null,
              trailing: HudToggle(
                key: const ValueKey('raven-sync'),
                value: _settings.ravenSync,
                onChanged: _settings.ravenApiKey != null || _settings.ravenSync
                    ? (enabled) => setState(() => _settings.ravenSync = enabled)
                    : null,
              ),
            );
          },
        ),
      ],
    ),
  ];

  List<Widget> _spanshPanels() => [
    PreferenceGroup(
      children: [
        ValueListenableBuilder<StarCatalogueState>(
          valueListenable: StarCatalogue.instance.state,
          builder: (final context, final catalogue, _) =>
              _starCatalogueTile(catalogue),
        ),
      ],
    ),
    PreferenceGroup(
      title: tr('Data'),
      children: [
        _SettingTile(
          leading: const Icon(Icons.flag_outlined),
          title: tr('Ask Spansh about colonies'),
          description: Text(
            tr(
              'Offers the Colonies layer of the Galaxy Map and colonies in '
              '"Find nearest…". E.D.N.A. sends Spansh a position and nothing '
              'about you, for the 100 colonies nearest to you and to where '
              'the map rests, at most every 10 seconds; answers are kept for '
              'a day. Off until you switch it on.',
            ),
          ),
          trailing: HudToggle(
            key: const ValueKey('spansh-colonies'),
            value: _settings.spanshColonies,
            onChanged: (final bool enabled) => setState(() {
              _settings.spanshColonies = enabled;
            }),
          ),
        ),
      ],
    ),
  ];

  Widget _starCatalogueTile(final StarCatalogueState c) {
    final stars = StarCatalogue.instance;
    Widget cancel() => TextButton(
      key: const ValueKey('stars-cancel'),
      onPressed: stars.cancel,
      child: Text(tr('Cancel')),
    );
    final percent = c.progress == null
        ? ''
        : ' ${formatDecimal(c.progress! * 100, digits: 1)} %';
    final value = switch (c.task) {
      _ when c.paused => tr('Paused') + percent,
      StarCatalogueTask.importing => tr('Importing…') + percent,
      StarCatalogueTask.updating => tr('Updating…') + percent,
      StarCatalogueTask.idle when c.installed =>
        tr('{systems} systems, as of {date}', {
          'systems': formatNumber(c.systems),
          'date': c.dumpOf == null ? '?' : formatDate(c.dumpOf!),
        }),
      StarCatalogueTask.idle => tr('Not downloaded'),
    };
    return _SettingTile(
      leading: const Icon(Icons.storage_outlined),
      title: tr('Star catalogue'),
      value: value,
      wrapValue: true,
      description: c.paused || c.task != StarCatalogueTask.idle
          ? _catalogueProgress(c)
          : Text(
              [
                tr(
                  'E.D.N.A. imports the full catalogue as it downloads '
                  '(about 6.6 GB), then checks daily for smaller updates.',
                ),
                if (c.installed && c.needsFullDownload)
                  tr(
                    'Spansh updates cover up to six months. Download the '
                    'full catalogue again to catch up.',
                  ),
                if (c.error != null) tr('Failed: {error}', {'error': c.error!}),
              ].join('\n\n'),
            ),
      trailing: switch (c.task) {
        _ when c.paused => Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton(
              key: const ValueKey('stars-resume'),
              onPressed: stars.resume,
              child: Text(tr('Resume')),
            ),
            cancel(),
          ],
        ),
        StarCatalogueTask.idle when !c.installed || c.needsFullDownload =>
          TextButton(
            key: const ValueKey('stars-install'),
            onPressed: () => unawaited(stars.install()),
            child: Text(tr('Download')),
          ),
        StarCatalogueTask.idle => TextButton(
          key: const ValueKey('stars-update'),
          onPressed: () => unawaited(stars.updateIfDue(force: true)),
          child: Text(tr('Update')),
        ),
        _ when c.stats?.finishing == true => null,
        _ when c.stats != null => TextButton(
          key: const ValueKey('stars-pause'),
          onPressed: stars.pause,
          child: Text(tr('Pause')),
        ),
        _ => cancel(),
      },
    );
  }

  String _catalogueTimeLeft(final Duration remaining) {
    if (remaining.inMinutes == 0) {
      return tr('{seconds} s', {'seconds': remaining.inSeconds});
    }
    final minutes = (remaining.inSeconds / Duration.secondsPerMinute).round();
    return minutes < Duration.minutesPerHour
        ? tr('{minutes} min', {'minutes': minutes})
        : formatDuration(Duration(minutes: minutes));
  }

  Widget _catalogueProgress(final StarCatalogueState c) {
    final bar = LinearProgressIndicator(value: c.progress);
    final stats = c.stats;
    if (stats == null) return bar;

    String mb(int bytes) => formatDecimal(bytes / 1000000);
    final accent = TextStyle(
      color: EdnaTheme.orange,
      fontWeight: FontWeight.w600,
    );
    Widget line(String detail, String rate) => Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      children: [
        Text(detail),
        if (!c.paused) Text(rate, style: accent),
      ],
    );

    return DefaultTextStyle.merge(
      style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bar,
          const SizedBox(height: 8),
          line(
            tr('{n} MB', {
              'n': '${mb(stats.receivedBytes)} / ${mb(stats.totalBytes)}',
            }),
            tr('{n} MB/s', {'n': formatDecimal(stats.megabytesPerSecond)}),
          ),
          const SizedBox(height: 4),
          line(
            tr('{processed} processed · {added} added', {
              'processed': formatNumber(stats.processed),
              'added': formatNumber(stats.added),
            }),
            tr('{n} systems/s', {
              'n': formatNumber(stats.systemsPerSecond.round()),
            }),
          ),
          if (stats.finishing || !c.paused && stats.remaining != null)
            const SizedBox(height: 4),
          if (stats.finishing)
            Text(tr('Finalizing catalogue…'), style: accent)
          else if (stats.remaining case final remaining? when !c.paused)
            line(
              tr('Estimated time left at the current import rate'),
              _catalogueTimeLeft(remaining),
            ),
          if (c.error case final error?) ...[
            const SizedBox(height: 4),
            Text(
              tr('Failed: {error}', {'error': error}),
              style: TextStyle(color: EdnaTheme.danger),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _edcasPanels() => [
    PreferenceGroup(
      title: tr('Data'),
      children: [
        _SettingTile(
          leading: const Icon(Icons.schedule),
          title: tr('Ask EDCAS about ticks'),
          description: Text(
            tr(
              'Shows on the local news page when the system you are in '
              'ticked last and when EDCAS expects the next tick. E.D.N.A. '
              'sends EDCAS the address of that system and nothing about you; '
              'it asks once per system and half hour at most. Off until you '
              'switch it on.',
            ),
          ),
          trailing: HudToggle(
            key: const ValueKey('edcas-fetch'),
            value: _settings.edcasFetchData,
            onChanged: (final bool enabled) => setState(() {
              _settings.edcasFetchData = enabled;
            }),
          ),
        ),
      ],
    ),
  ];

  List<Widget> _edastroPanels() => [
    PreferenceGroup(
      title: tr('Data'),
      children: [
        _SettingTile(
          leading: const Icon(Icons.travel_explore),
          title: tr('Ask EDAstro about systems'),
          description: Text(
            tr(
              'Allow connected clients to request system reports from EDAstro. '
              'The server sends the system address and position and caches '
              'the result for one day.',
            ),
          ),
          trailing: HudToggle(
            key: const ValueKey('edastro-fetch'),
            value: _settings.edastroFetchData,
            onChanged: (final bool enabled) => setState(() {
              _settings.edastroFetchData = enabled;
            }),
          ),
        ),
        if (EdnaAppSettings.communityUploads)
          ListenableBuilder(
            listenable: EdastroUpload.instance,
            builder: (final context, _) {
              final upload = EdastroUpload.instance;
              return _SettingTile(
                leading: const Icon(Icons.upload_outlined),
                title: tr('Send data to EDAstro (trial)'),
                value: !_settings.edastroSendData || upload.at == null
                    ? null
                    : upload.error ?? tr('{n} events sent', {'n': upload.sent}),
                description: Text(
                  tr(
                    'Sends EDAstro the organisms you scan, your fleet '
                    'carrier and the stations you dock at, without your '
                    'name - only the events EDAstro asks for. A trial: '
                    'EDAstro has not yet confirmed that E.D.N.A. may send. '
                    'Off until you switch it on.',
                  ),
                ),
                trailing: HudToggle(
                  key: const ValueKey('edastro-send'),
                  value: _settings.edastroSendData,
                  onChanged: (final bool enabled) => setState(() {
                    _settings.edastroSendData = enabled;
                  }),
                ),
              );
            },
          ),
      ],
    ),
  ];

  List<Widget> _aiPanels() => [
    const _NoCredentialStore(),
    PreferenceGroup(
      title: tr('MCP Server'),
      children: [
        ListenableBuilder(
          listenable: McpServer.instance,
          builder: (final BuildContext context, final Widget? _) {
            final mcp = McpServer.instance;
            final url = mcp.url?.toString();
            final token = _settings.mcpToken;
            void copy(final String text) =>
                unawaited(Clipboard.setData(ClipboardData(text: text)));
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SettingTile(
                  leading: const Icon(Icons.smart_toy_outlined),
                  title: tr('Allow AI assistants'),
                  value: _settings.mcpEnabled
                      ? (mcp.error != null
                            ? tr('Could not start: {error}', {
                                'error': mcp.error,
                              })
                            : url)
                      : null,
                  description: Text(
                    tr(
                      'Only programs on this computer can connect, and only '
                      'with the token below. Web pages cannot. What the '
                      'assistant reads goes to the AI service it uses.',
                    ),
                  ),
                  trailing: HudToggle(
                    key: const ValueKey('mcp-enabled'),
                    value: _settings.mcpEnabled,
                    onChanged: (final bool enabled) => setState(() {
                      _settings.mcpEnabled = enabled;
                    }),
                  ),
                ),
                if (_settings.mcpEnabled && token.isNotEmpty) ...[
                  _SettingTile(
                    leading: const Icon(Icons.key_outlined),
                    title: tr('Token'),
                    description: Text(
                      tr(
                        'The assistant sends it as a bearer token in the '
                        'Authorization header. A new token shuts out every '
                        'assistant which has the old one.',
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: const ValueKey('mcp-copy-token'),
                          tooltip: tr('Copy'),
                          icon: const Icon(Icons.copy),
                          onPressed: () => copy(token),
                        ),
                        IconButton(
                          key: const ValueKey('mcp-renew-token'),
                          tooltip: tr('New token'),
                          icon: const Icon(Icons.autorenew),
                          onPressed: () =>
                              setState(() => _settings.renewMcpToken()),
                        ),
                      ],
                    ),
                  ),
                  if (url != null)
                    _SettingTile(
                      leading: const Icon(Icons.terminal),
                      title: tr('Claude Code'),
                      value:
                          'claude mcp add --transport http edna $url '
                          '--header "Authorization: Bearer …"',
                      description: Text(
                        tr(
                          'Copies the command which adds E.D.N.A. to Claude '
                          'Code, token included. Other assistants take the '
                          'same address and header.',
                        ),
                      ),
                      trailing: IconButton(
                        key: const ValueKey('mcp-copy-command'),
                        tooltip: tr('Copy'),
                        icon: const Icon(Icons.copy),
                        onPressed: () => copy(
                          'claude mcp add --transport http edna $url '
                          '--header "Authorization: Bearer $token"',
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ],
    ),
  ];

  List<Widget> _telemetryPanels() => [
    const _NoCredentialStore(),
    PreferenceGroup(
      title: 'OTLP/HTTP',
      children: [
        ListenableBuilder(
          listenable: Telemetry.instance,
          builder: (final BuildContext context, final Widget? _) {
            final telemetry = Telemetry.instance;
            return _SettingTile(
              leading: const Icon(Icons.insights),
              title: tr('Send telemetry'),
              value: !_settings.telemetryEnabled
                  ? null
                  : telemetry.error != null
                  ? tr('Failed: {error}', {'error': telemetry.error})
                  : telemetry.lastSent != null
                  ? tr('Sent at {time}', {
                      'time': formatDateTime(
                        telemetry.lastSent!,
                        seconds: true,
                      ),
                    })
                  : tr('Not sent yet'),
              description: Text(
                tr(
                  'Sends to an OpenTelemetry endpoint of yours, such as a '
                  'collector, with OTLP over HTTP, as JSON.',
                ),
              ),
              trailing: HudToggle(
                key: const ValueKey('telemetry-enabled'),
                value: _settings.telemetryEnabled,
                onChanged: (final bool enabled) => setState(() {
                  _settings.telemetryEnabled = enabled;
                }),
              ),
            );
          },
        ),
        _SettingTile(
          leading: const Icon(Icons.dns_outlined),
          title: tr('Endpoint'),
          value: _settings.telemetryEndpoint.isNotEmpty
              ? _settings.telemetryEndpoint
              : (HostEnvironment.variable('OTEL_EXPORTER_OTLP_ENDPOINT') ??
                        Telemetry.defaultEndpoint) +
                    tr(' (default)'),
          description: Text(
            tr(
              'The base address: logs go to /v1/logs, metrics to '
              '/v1/metrics. Left empty, OTEL_EXPORTER_OTLP_ENDPOINT or '
              '{endpoint}.',
              {'endpoint': Telemetry.defaultEndpoint},
            ),
          ),
          onTap: () => _showTextDialog(
            title: tr('Endpoint'),
            hint: Telemetry.defaultEndpoint,
            value: _settings.telemetryEndpoint,
            problem: (final String value) =>
                value.isEmpty || Telemetry.isEndpoint(value)
                ? null
                : tr('Not an http or https address: {url}', {'url': value}),
            save: (final String value) => _settings.telemetryEndpoint = value,
          ),
        ),
        _SettingTile(
          leading: const Icon(Icons.key_outlined),
          title: tr('Headers'),
          value: _settings.telemetryHeaders.isNotEmpty
              // The keys only: the values may be credentials.
              ? Telemetry.parseHeaders(
                  _settings.telemetryHeaders,
                ).keys.join(', ')
              : tr('Not configured'),
          description: Text(
            tr(
              'Sent with every export, such as the credentials of the '
              'endpoint. Without any, those of OTEL_EXPORTER_OTLP_HEADERS.',
            ),
          ),
          onTap: () async {
            final headers = await showHeadersDialog(
              context,
              Telemetry.parseHeaders(_settings.telemetryHeaders),
            );
            if (headers == null || !mounted) return;
            setState(
              () =>
                  _settings.telemetryHeaders = Telemetry.formatHeaders(headers),
            );
          },
        ),
      ],
    ),
    PreferenceGroup(
      title: tr('Signals'),
      children: [
        _SettingTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: tr('Logs'),
          description: Text(
            tr(
              'Every entry of the log from the moment telemetry is switched '
              'on: what E.D.N.A. says and its requests to other services, as '
              'the debug page shows them, keys and tokens blanked out.',
            ),
          ),
          trailing: HudToggle(
            key: const ValueKey('telemetry-logs'),
            value: _settings.telemetryLogs,
            onChanged: (final bool enabled) => setState(() {
              _settings.telemetryLogs = enabled;
            }),
          ),
        ),
        _SettingTile(
          leading: const Icon(Icons.speed_outlined),
          title: tr('Metrics'),
          description: Text(
            tr(
              'edna.info, once a minute: the version and installation of '
              'E.D.N.A., the operating system, and the version, build, '
              'language and mode of the running game. Nothing about your '
              'commander.',
            ),
          ),
          trailing: HudToggle(
            key: const ValueKey('telemetry-metrics'),
            value: _settings.telemetryMetrics,
            onChanged: (final bool enabled) => setState(() {
              _settings.telemetryMetrics = enabled;
            }),
          ),
        ),
      ],
    ),
  ];

  /// The page of each kind of hardware, chosen along the bottom.
  Widget _hardwarePages() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: IndexedStack(
          index: _hardwareTab,
          children: [
            for (final (id, panels) in [
              ('x52', _x52Panels),
              ('razer', _razerPanels),
              ('qmk', _qmkPanels),
              ('bequiet', _beQuietPanels),
            ])
              SingleChildScrollView(
                key: PageStorageKey('prefs-list-hardware-$id'),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: panels(),
                ),
              ),
          ],
        ),
      ),
      HudTabBar(
        key: const ValueKey('hardware-nav'),
        selected: _hardwareTab,
        onSelected: (final i) => setState(() => _hardwareTab = i),
        tabs: const [
          HudTab(
            key: ValueKey('hardware-tab-x52'),
            icon: Icons.sports_esports_outlined,
            label: 'X52',
          ),
          HudTab(
            key: ValueKey('hardware-tab-razer'),
            icon: Icons.light_outlined,
            label: 'Razer Chroma',
          ),
          HudTab(
            key: ValueKey('hardware-tab-qmk'),
            icon: Icons.keyboard_outlined,
            label: 'QMK',
          ),
          HudTab(
            key: ValueKey('hardware-tab-bequiet'),
            icon: Icons.keyboard_alt_outlined,
            label: 'be quiet!',
          ),
        ],
      ),
    ],
  );

  List<Widget> _razerPanels() => [
    PreferenceGroup(
      title: 'Razer Chroma',
      children: [
        if (!DeviceLights.razer.supported)
          _SettingTile(
            key: const ValueKey('razer-linux-only'),
            leading: const Icon(Icons.info_outline),
            title: tr('Linux and Windows only'),
            description: Text(
              tr(
                'Sorry: E.D.N.A. can light Razer devices on Linux, with the '
                'OpenRazer driver, and on Windows, with Razer Synapse, only.',
              ),
            ),
          )
        else ...[
          _SettingTile(
            leading: const Icon(Icons.light_outlined),
            title: tr('Light Razer devices'),
            description: Text(
              _windows
                  ? tr(
                      'E.D.N.A. lights your Razer devices in the colour of the '
                      'HUD, flashes them red in danger, as the X52, and lets '
                      'them breathe in the colours of hyperspace during a '
                      'jump, through Razer Synapse. When this is turned off, '
                      'Synapse lights them as before.',
                    )
                  : tr(
                      'E.D.N.A. lights your Razer devices in the colour of the '
                      'HUD, flashes them red in danger, as the X52, and lets '
                      'them breathe in the colours of hyperspace during a '
                      'jump. Devices without breathing stay in the first of '
                      'these colours. Their own lighting cannot be read: when '
                      'this is turned off, they keep the colour of the HUD.',
                    ),
            ),
            trailing: HudToggle(
              key: const ValueKey('razer-chroma'),
              value: _settings.razerChroma,
              onChanged: (final bool value) =>
                  setState(() => _settings.razerChroma = value),
            ),
          ),
          if (_settings.razerChroma)
            ListenableBuilder(
              listenable: DeviceLights.razer,
              builder: (final context, _) => _LightsState(
                name: 'razer',
                lights: DeviceLights.razer,
                ready: _windows
                    ? tr('Lit through Razer Synapse.')
                    : tr('Lit through the OpenRazer driver.'),
                noDriver: _windows
                    ? tr(
                        'Razer Synapse does not answer. Install it with Chroma '
                        'Connect, which brings the Chroma SDK, and keep it '
                        'running.',
                      )
                    : tr(
                        'The OpenRazer driver is not loaded. Install it as '
                        'openrazer.github.io describes for your distribution; '
                        'its daemon is not needed.',
                      ),
                notFound: tr('No Razer device with lights found.'),
                noAccess: tr(
                  'E.D.N.A. may not write to the Razer devices. Add the user '
                  'at the computer to the group plugdev, then log in again:',
                ),
                command: (_) => r'sudo gpasswd -a "$USER" plugdev',
              ),
            ),
        ],
      ],
    ),
    if (DeviceLights.razer.supported && _settings.razerChroma)
      ListenableBuilder(
        listenable: Listenable.merge([DeviceLights.razer, _settings]),
        builder: (final context, _) {
          final devices = DeviceLights.razer.devices;
          if (devices.isEmpty) return const SizedBox.shrink();
          final off = _settings.razerChromaOff;
          return PreferenceGroup(
            title: _windows ? tr('Kinds of devices') : tr('Devices'),
            children: [
              // Synapse lights all devices of a kind together and does not
              // tell which are connected.
              if (_windows)
                _SettingTile(
                  title: tr('All kinds Synapse knows'),
                  description: Text(
                    tr(
                      'Synapse lights all devices of a kind together and does '
                      'not tell which are connected: turn off the kinds E.D.N.A. '
                      'is to leave alone.',
                    ),
                  ),
                ),
              for (final device in devices)
                _SettingTile(
                  title: device.label,
                  trailing: HudToggle(
                    key: ValueKey('razer-device-${device.id}'),
                    value: !off.contains(device.id),
                    onChanged: (final bool on) => _settings.razerChromaOff = on
                        ? ({...off}..remove(device.id))
                        : {...off, device.id},
                  ),
                ),
            ],
          );
        },
      ),
  ];

  List<Widget> _qmkPanels() => [
    PreferenceGroup(
      title: 'QMK',
      children: [
        if (!DeviceLights.qmk.supported)
          _SettingTile(
            key: const ValueKey('qmk-linux-only'),
            leading: const Icon(Icons.info_outline),
            title: tr('Linux only'),
            description: Text(
              tr('Sorry: E.D.N.A. can light QMK keyboards on Linux only.'),
            ),
          )
        else ...[
          _SettingTile(
            leading: const Icon(Icons.keyboard_outlined),
            title: tr('Light QMK keyboards'),
            description: Text(
              tr(
                'E.D.N.A. lights your keyboards with QMK and VIA in the colour '
                'of the HUD, flashes them red in danger, as the X52, and lets '
                'them breathe in the colours of hyperspace during a jump. '
                'Lights in one colour only get brighter and darker. Nothing is '
                'saved on the keyboard: when this is turned off, it gets its '
                'own lighting back.',
              ),
            ),
            trailing: HudToggle(
              key: const ValueKey('qmk-lights'),
              value: _settings.qmkLights,
              onChanged: (final bool value) =>
                  setState(() => _settings.qmkLights = value),
            ),
          ),
          if (_settings.qmkLights)
            ListenableBuilder(
              listenable: DeviceLights.qmk,
              builder: (final context, _) => _LightsState(
                name: 'qmk',
                lights: DeviceLights.qmk,
                ready: tr('Lit through VIA.'),
                noDriver: '',
                notFound: tr(
                  'No keyboard with VIA found. E.D.N.A. lights keyboards whose '
                  'QMK firmware has VIA turned on, as the VIA app does.',
                ),
                noAccess: tr(
                  'E.D.N.A. may not write to the keyboard. Let the user at the '
                  'computer write to it with a udev rule:',
                ),
                command: (detail) => _udevSetup('qmk', detail),
              ),
            ),
        ],
      ],
    ),
    if (DeviceLights.qmk.supported && _settings.qmkLights)
      ListenableBuilder(
        listenable: Listenable.merge([DeviceLights.qmk, _settings]),
        builder: (final context, _) {
          final off = _settings.qmkLightsOff;
          final keyboards = <String, List<QmkLights>>{};
          for (final lights in DeviceLights.qmk.devices) {
            (keyboards[lights.keyboard] ??= []).add(lights);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final groups in keyboards.values)
                PreferenceGroup(
                  title: groups.first.name,
                  children: [
                    for (final lights in groups)
                      _SettingTile(
                        title: lights.label,
                        description: Text(lights.group.description),
                        trailing: HudToggle(
                          key: ValueKey('qmk-lights-${lights.id}'),
                          value: !off.contains(lights.id),
                          onChanged: (final bool on) =>
                              _settings.qmkLightsOff = on
                              ? ({...off}..remove(lights.id))
                              : {...off, lights.id},
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
  ];

  /// The udev rule which lets the user at the computer write to the [kind]
  /// of device with the USB vendor and product ID in [detail], and how to
  /// apply it.
  static String _udevSetup(final String kind, final String? detail) {
    final ids = (detail ?? '').split(':');
    final (vendor, product) = ids.length >= 2
        ? (ids[0], ids[1])
        : ('VVVV', 'PPPP');
    return "sudo tee /etc/udev/rules.d/60-edna-$kind-$vendor-$product.rules <<'EOF'\n"
        'KERNEL=="hidraw*", SUBSYSTEM=="hidraw", '
        'ATTRS{idVendor}=="$vendor", ATTRS{idProduct}=="$product", '
        'TAG+="uaccess"\n'
        'EOF\n'
        'sudo udevadm control --reload-rules\n'
        'sudo udevadm trigger --subsystem-match=hidraw';
  }

  List<Widget> _beQuietPanels() {
    final lights = DeviceLights.lampArray;
    final supported = lights.supported && DarkMountKeys.instance.supported;
    final enabled = supported && _settings.darkMount;
    return [
      PreferenceGroup(
        title: tr('be quiet! Dark Mount'),
        children: [
          if (!supported)
            _SettingTile(
              key: const ValueKey('dark-mount-linux-only'),
              leading: const Icon(Icons.info_outline),
              title: tr('Linux only'),
              description: Text(
                tr('E.D.N.A. supports the Dark Mount on Linux only.'),
              ),
            )
          else
            _SettingTile(
              leading: const Icon(Icons.keyboard_outlined),
              title: tr('Connect to Elite Dangerous'),
              description: Text(
                tr(
                  'The edge LEDs pulse blue during hyperspace jumps and red in danger. The keys keep their colours. '
                  'Your colours return after effects and stay on when E.D.N.A. closes. '
                  'Close IO Center before connecting.',
                ),
              ),
              trailing: HudToggle(
                key: const ValueKey('dark-mount'),
                value: enabled,
                onChanged: (value) =>
                    setState(() => _settings.darkMount = value),
              ),
            ),
          if (enabled)
            _SettingTile(
              leading: const Icon(Icons.apps),
              title: tr('Key assignments'),
              description: Text(
                tr(
                  'Click a display key above the numpad to assign a game action. '
                  'Icons and key assignments stay on the keyboard when you turn this off or close E.D.N.A.',
                ),
              ),
              trailing: HudToggle(
                key: const ValueKey('dark-mount-keys'),
                value: _settings.darkMountKeysOn,
                onChanged: (value) =>
                    setState(() => _settings.darkMountKeysOn = value),
              ),
            ),
          if (enabled && _settings.darkMountKeysOn)
            ListenableBuilder(
              listenable: Listenable.merge([DarkMountKeys.instance, lights]),
              builder: (context, _) => _darkMountState(lights.status),
            ),
          if (enabled)
            ListenableBuilder(
              listenable: lights,
              builder: (context, _) => lights.status == LightStatus.ready
                  ? const SizedBox.shrink()
                  : _LightsState(
                      name: 'lamp-array',
                      lights: lights,
                      ready: '',
                      noDriver: '',
                      notFound: tr('No Dark Mount found.'),
                      noAccess: tr(
                        'E.D.N.A. may not write to the keyboard. Let the user at the '
                        'computer write to it with a udev rule:',
                      ),
                      command: (detail) => _udevSetup('bequiet', detail),
                    ),
            ),
        ],
      ),
      if (enabled)
        ListenableBuilder(
          listenable: Listenable.merge([lights, DarkMountKeys.instance]),
          builder: (context, _) {
            final device = lights.devices.firstOrNull;
            if (device == null) return const SizedBox.shrink();
            final detected = DarkMountKeys.instance.layout;
            final layout = detected ?? _settings.darkMountLayout;
            String name(DarkMountLayout value) => switch (value) {
              DarkMountLayout.us => tr('US ANSI'),
              DarkMountLayout.de => tr('DE ISO'),
              DarkMountLayout.uk => tr('UK ISO'),
              DarkMountLayout.fr => tr('FR ISO'),
            };
            return PreferenceGroup(
              title: tr('Keyboard'),
              children: [
                _SettingTile(
                  title: tr('{keys} keys · {edge} edge LEDs', {
                    'keys': device.keyCount(layout),
                    'edge': device.edge,
                  }),
                  description: Text(
                    lights.previewing
                        ? tr('Colour editing is paused during the preview.')
                        : tr('Choose a colour, then click an LED to apply it.'),
                  ),
                  titleSuffix: !device.knownLayout
                      ? null
                      : Tooltip(
                          message: tr('Physical keyboard layout'),
                          child: detected != null
                              ? Text(name(detected))
                              : SizedBox(
                                  width: 124,
                                  child: _PreferenceDropdown<DarkMountLayout>(
                                    key: const ValueKey('dark-mount-layout'),
                                    value: layout,
                                    onChanged: (value) {
                                      if (value == null) return;
                                      setState(
                                        () => _settings.darkMountLayout = value,
                                      );
                                    },
                                    items: [
                                      for (final item in DarkMountLayout.values)
                                        DropdownMenuItem(
                                          value: item,
                                          child: Text(name(item)),
                                        ),
                                    ],
                                  ),
                                ),
                        ),
                  trailingWidth: 48,
                  trailing: Tooltip(
                    message: tr('Reset LED colours'),
                    child: IconButton(
                      key: const ValueKey('dark-mount-reset-layout'),
                      icon: const Icon(Icons.restart_alt),
                      onPressed: lights.previewing
                          ? null
                          : _settings.resetDarkMountColours,
                    ),
                  ),
                ),
                DarkMountLightsEditor(
                  device: device,
                  layout: layout,
                  preview: lights.previewing ? lights.previewFrame : null,
                ),
                // The IndexedStack keeps inactive tabs mounted.
                if (_hardwareTab == 3) const LightEffectPreviews(),
              ],
            );
          },
        ),
    ];
  }

  /// How the display keys are doing, and what to do about it. The keyboard
  /// missing, or E.D.N.A. not allowed to write to it, is told once: by the
  /// state of its lights, [lights], if they tell it.
  Widget _darkMountState(final LightStatus lights) {
    final keys = DarkMountKeys.instance;
    final status = keys.status;
    final (icon, colour, text) = switch (status) {
      _ when darkMountToldByLights(status, lights) => (null, null, ''),
      DarkMountStatus.off || DarkMountStatus.unsupported => (null, null, ''),
      DarkMountStatus.waitingForBindings => (
        Icons.keyboard_outlined,
        EdnaTheme.warn,
        tr('Waiting for the Elite Dangerous key bindings.'),
      ),
      DarkMountStatus.ready => (
        Icons.check_circle_outline,
        EdnaTheme.ok,
        tr('The display keys are ready.'),
      ),
      DarkMountStatus.notFound => (
        Icons.usb_off,
        EdnaTheme.warn,
        tr('No Dark Mount found.'),
      ),
      DarkMountStatus.noNumpad => (
        Icons.extension_off_outlined,
        EdnaTheme.warn,
        tr('The numpad with the display keys is not attached.'),
      ),
      DarkMountStatus.otherApp => (
        Icons.hourglass_empty,
        EdnaTheme.warn,
        tr(
          'Another program, such as IO Center, has the keyboard. E.D.N.A. '
          'takes it once it is closed.',
        ),
      ),
      DarkMountStatus.noAccess => (
        Icons.lock_outline,
        EdnaTheme.warn,
        tr(
          'E.D.N.A. may not write to the keyboard. Let the user at the '
          'computer write to it with a udev rule:',
        ),
      ),
      DarkMountStatus.failed => (
        Icons.error_outline,
        EdnaTheme.warn,
        tr('Display keys · Retrying automatically ({reason})', {
          'reason': keys.detail,
        }),
      ),
    };
    if (icon == null) return const SizedBox.shrink();
    final help = status == DarkMountStatus.noAccess
        ? _udevSetup('bequiet', keys.detail)
        : null;
    return Padding(
      key: ValueKey('dark-mount-state-${status.name}'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: colour),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: Theme.of(context).textTheme.bodySmall),
              ),
            ],
          ),
          if (help != null) ...[
            const SizedBox(height: 8),
            SelectableText(
              help,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                fontFamilyFallback: const ['DejaVu Sans Mono'],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _x52Panels() => [
    PreferenceGroup(
      title: 'Logitech X52 Pro',
      children: [
        if (!X52Display.supported)
          _SettingTile(
            key: const ValueKey('x52-linux-only'),
            leading: const Icon(Icons.info_outline),
            title: tr('Linux only'),
            description: Text(
              tr('Sorry: E.D.N.A. can control the X52 on Linux only.'),
            ),
          )
        else ...[
          _SettingTile(
            leading: const Icon(Icons.sports_esports_outlined),
            title: tr('Connect to Elite Dangerous'),
            titleSuffix: const X52InfoButton(),
            description: Text(
              tr(
                'E.D.N.A. drives the display, the lights and the mode '
                'selector of the X52 while you play.',
              ),
            ),
            trailing: HudToggle(
              key: const ValueKey('x52-display'),
              value: _settings.x52Display,
              onChanged: (final bool value) =>
                  setState(() => _settings.x52Display = value),
            ),
          ),
          if (_settings.x52Display)
            ListenableBuilder(
              listenable: X52Display.instance,
              builder: (final context, _) =>
                  _X52State(display: X52Display.instance),
            ),
        ],
      ],
    ),
    // Only while an X52 is connected and E.D.N.A. drives it: it is set up on
    // the stick there is.
    if (X52Display.supported && _settings.x52Display)
      ListenableBuilder(
        listenable: X52Display.instance,
        builder: (final context, _) =>
            X52Display.instance.status != X52Status.ready
            ? const SizedBox.shrink()
            : PreferenceGroup(
                title: tr('Lights, display and ministick'),
                children: [
                  _SettingTile(
                    leading: const Icon(Icons.tune),
                    title: tr('Set up on the drawing'),
                    description: Text(
                      tr(
                        'Each mode of the stick has its own page. Point at a '
                        'callout to find its control on the drawing.',
                      ),
                    ),
                  ),
                  const X52ModePages(),
                ],
              ),
      ),
  ];

  List<Widget> _cameraPanels() => [
    ValueListenableBuilder<ScreenshotProgress?>(
      valueListenable: SessionStorage().screenshots.progress,
      builder: (final context, final progress, _) {
        final busy = progress?.running == true;
        final format = _settings.screenshotFormat;
        final auto = tr('Automatically convert new screenshots');
        final archive = tr('Archive original BMP files');
        final lossless = tr('Lossless WebP');
        return PreferenceGroup(
          title: tr('Screenshots'),
          children: [
            _SettingTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: auto,
              trailingWidth: 48,
              trailing: HudToggle(
                key: const ValueKey('screenshots-auto'),
                semanticLabel: auto,
                value: _settings.convertScreenshots,
                onChanged: (value) =>
                    setState(() => _settings.convertScreenshots = value),
              ),
            ),
            _SettingTile(
              leading: const Icon(Icons.image_outlined),
              title: tr('Output format'),
              description: Text(
                tr(
                  'Shared files may reveal your commander name and location. '
                  'Use Copy in the gallery to share only the image.',
                ),
              ),
              trailing: _PreferenceDropdown<ScreenshotFormat>(
                key: const ValueKey('screenshots-format'),
                value: format,
                onChanged: busy
                    ? null
                    : (format) {
                        if (format != null) {
                          setState(() => _settings.screenshotFormat = format);
                        }
                      },
                items: [
                  for (final format in ScreenshotFormat.values)
                    DropdownMenuItem(value: format, child: Text(format.label)),
                ],
              ),
            ),
            if (format == ScreenshotFormat.webp)
              _SettingTile(
                leading: const Icon(Icons.high_quality_outlined),
                title: lossless,
                trailingWidth: 48,
                trailing: HudToggle(
                  key: const ValueKey('screenshots-webp-lossless'),
                  semanticLabel: lossless,
                  value: _settings.screenshotWebpLossless,
                  onChanged: busy
                      ? null
                      : (value) => setState(
                          () => _settings.screenshotWebpLossless = value,
                        ),
                ),
              ),
            if (format == ScreenshotFormat.jpeg ||
                (format == ScreenshotFormat.webp &&
                    !_settings.screenshotWebpLossless))
              _screenshotQuality(format, busy),
            _SettingTile(
              leading: const Icon(Icons.archive_outlined),
              title: archive,
              description: Text(
                tr(
                  'After successful conversion, E.D.N.A. moves the BMP to '
                  '“originals” or deletes it if this option is off.',
                ),
              ),
              trailingWidth: 48,
              trailing: HudToggle(
                key: const ValueKey('screenshots-archive'),
                semanticLabel: archive,
                value: _settings.archiveOriginalScreenshots,
                onChanged: busy
                    ? null
                    : (value) => setState(
                        () => _settings.archiveOriginalScreenshots = value,
                      ),
              ),
            ),
            _SettingTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: tr('Existing screenshots'),
              description: progress == null
                  ? Text(
                      tr(
                        'Checks your journals and converts only BMP files with a matching Screenshot event.',
                      ),
                    )
                  : _conversionProgress(progress),
              trailingWidth: 248,
              trailing: busy
                  ? TextButton(
                      key: const ValueKey('screenshots-stop'),
                      onPressed: SessionStorage().screenshots.stop,
                      child: Text(tr('Stop')),
                    )
                  : FilledButton(
                      key: const ValueKey('screenshots-convert'),
                      onPressed: SessionStorage().screenshots.convertExisting,
                      child: Text(
                        tr('Convert now'),
                        textAlign: TextAlign.center,
                      ),
                    ),
            ),
          ],
        );
      },
    ),
  ];

  Widget _overlaySlider({
    required final String id,
    required final String title,
    required final int value,
    required final ValueChanged<int> onChanged,
    final int min = 0,
    final int max = 100,
  }) {
    return _SettingTile(
      title: title,
      trailingWidth: 280,
      trailing: Row(
        children: [
          Expanded(
            child: Semantics(
              label: title,
              child: Slider(
                key: ValueKey('game-overlay-$id'),
                min: min.toDouble(),
                max: max.toDouble(),
                divisions: max - min,
                value: value.toDouble(),
                semanticFormatterCallback: (value) => '${value.round()}%',
                onChanged: (value) => onChanged(value.round()),
                onChangeEnd: (_) => _settings.saveOverlayAppearance(),
              ),
            ),
          ),
          SizedBox(width: 48, child: Text('$value%', textAlign: TextAlign.end)),
        ],
      ),
    );
  }

  Widget _screenshotQuality(final ScreenshotFormat format, final bool busy) {
    final jpeg = format == ScreenshotFormat.jpeg;
    final title = jpeg ? tr('JPEG quality') : tr('WebP quality');
    var quality = jpeg
        ? _settings.screenshotJpegQuality
        : _settings.screenshotWebpQuality;
    // Keep dragging local to the slider and write the preference once.
    return _SettingTile(
      leading: const Icon(Icons.tune),
      title: title,
      trailingWidth: 280,
      trailing: StatefulBuilder(
        builder: (context, update) => Row(
          children: [
            Expanded(
              child: Semantics(
                label: title,
                child: Slider(
                  key: ValueKey('screenshots-${format.name}-quality'),
                  min: 1,
                  max: 100,
                  divisions: 99,
                  value: quality.toDouble(),
                  semanticFormatterCallback: (value) => '${value.round()}',
                  onChanged: busy
                      ? null
                      : (value) => update(() => quality = value.round()),
                  onChangeEnd: (value) {
                    if (jpeg) {
                      _settings.screenshotJpegQuality = value.round();
                    } else {
                      _settings.screenshotWebpQuality = value.round();
                    }
                  },
                ),
              ),
            ),
            SizedBox(
              width: 36,
              child: Text('$quality', textAlign: TextAlign.end),
            ),
          ],
        ),
      ),
    );
  }

  Widget _conversionProgress(final ScreenshotProgress progress) {
    if (progress.directoryError || progress.journalError) {
      return Text(
        progress.journalError
            ? tr('Could not read the journal folder.')
            : tr('Could not read the screenshots folder.'),
        style: TextStyle(color: EdnaTheme.danger),
      );
    }
    if (progress.running) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (progress.total == 0)
            Text(tr('Looking up screenshots in journals…'))
          else
            Text(
              tr('{done} of {total} processed', {
                'done': formatNumber(progress.done),
                'total': formatNumber(progress.total),
              }),
            ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: progress.total == 0 ? null : progress.done / progress.total,
          ),
        ],
      );
    }
    if (progress.total == 0) return Text(tr('No matching BMP files found.'));
    return Text(
      tr('{converted} converted, {skipped} skipped, {failed} failed', {
        'converted': formatNumber(progress.converted),
        'skipped': formatNumber(progress.skipped),
        'failed': formatNumber(progress.failed),
      }),
    );
  }

  List<Widget> _eddnPanels() => [
    PreferenceGroup(
      title: tr('Sharing'),
      children: [
        ListenableBuilder(
          listenable: EddnUpload.instance,
          builder: (final BuildContext context, final Widget? _) {
            final upload = EddnUpload.instance.status;
            return _SettingTile(
              leading: const Icon(Icons.hub_outlined),
              title: tr('Send data to EDDN'),
              value: !upload.enabled
                  ? null
                  : upload.heldBack != null
                  ? tr(
                      'Paused: game {version} is newer than this version of '
                      'E.D.N.A. knows',
                      {'version': upload.heldBack},
                    )
                  : tr('{queued} waiting, {sent} sent', {
                      'queued': upload.queued,
                      'sent': upload.sent,
                    }),
              description: Text(
                tr(
                  'Shares what you find with the Elite Dangerous '
                  'Data Network, which feeds Spansh, EDSM, Inara '
                  'and the rest: systems, bodies, signals, markets, '
                  'outfitting, shipyards and plotted routes - '
                  'without anything personal. You are known to it '
                  'by a hash of your commander name, not the name. '
                  'Only what happens after you switch this on, '
                  'nothing of a beta or the legacy game. Off until '
                  'you say otherwise.',
                ),
              ),
              trailing: HudToggle(
                key: const ValueKey('eddn-send'),
                value: _settings.eddnSendData,
                onChanged: (final bool enabled) => setState(() {
                  _settings.eddnSendData = enabled;
                }),
              ),
            );
          },
        ),
      ],
    ),
  ];

  /// The row which tells whether the journal of the player is being read.
  Widget _journalStatus(final BuildContext context) {
    final online = _playerJournal.status.online;
    final color = online ? EdnaTheme.ok : Colors.grey;
    return Row(
      children: [
        Icon(
          online ? Icons.check_circle_outline : Icons.offline_bolt_outlined,
          size: 16.0,
          color: color,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            online
                ? tr('Player Journal is Online')
                : tr('Player Journal is Offline'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }

  /// Lets the player enter a text for a preference, e.g. the id Frontier gave
  /// their application, see `_showJournalDirectoryDialog`.
  /// The account of the player at a rescue group, as the group's docs
  /// describe it, see [RescueNetwork]: the nickname registered there and the
  /// IRC server. No password: an IRC client asks for it when it connects.
  Widget _rescueSection(final RescueNetwork network, final String title) {
    final group = network.service.name;
    final nickname = _settings.rescueSetting(group, 'nickname');
    final cmdr = SessionStorage().commander?.name;
    final derived = cmdr == null ? null : fuelRatsNickname(cmdr);
    final server = network.server(_settings.rescueSetting(group, 'server'));
    final host = Uri.parse(network.nicknamePage).host;
    return PreferenceGroup(
      title: title,
      children: [
        _SettingTile(
          leading: const Icon(Icons.badge_outlined),
          title: tr('IRC Nickname'),
          value: nickname?.isNotEmpty == true
              ? nickname
              : derived != null
              ? tr('Not set - {nick} from your commander name', {
                  'nick': derived,
                })
              : tr('Not set'),
          description: Text(
            tr(
              'The nickname registered with your account at {site} - '
              'there, not with NickServ. E.D.N.A. would talk to the group '
              'by it on IRC, logging in by SASL. Your password is never '
              'kept: it is asked for when connecting.',
              {'site': host},
            ),
          ),
          onTap: () => _showTextDialog(
            title: tr('{group} IRC Nickname', {'group': title}),
            hint:
                derived ?? tr('Nickname registered at {site}', {'site': host}),
            value: nickname,
            problem: (final value) => nicknameProblem(network, value),
            save: (final value) =>
                _settings.setRescueSetting(group, 'nickname', value),
          ),
        ),
        _SettingTile(
          leading: const Icon(Icons.dns_outlined),
          title: tr('IRC Server'),
          value: network.servers.length == 1
              ? '${server.host}:${server.port} (TLS)'
              : null,
          description: Text(
            tr('Where to reach them; cases are worked in {channel}.', {
              'channel': network.channel,
            }),
          ),
          trailing: network.servers.length == 1
              ? null
              : _PreferenceDropdown<String>(
                  key: ValueKey('rescue-server-$group'),
                  value: server.host,
                  onChanged: (final value) => setState(
                    () => _settings.setRescueSetting(
                      group,
                      'server',
                      value == network.servers.first.host ? null : value,
                    ),
                  ),
                  items: [
                    for (final s in network.servers)
                      DropdownMenuItem(
                        value: s.host,
                        child: Text(tr(s.region)),
                      ),
                  ],
                ),
        ),
        _SettingTile(
          leading: const Icon(Icons.open_in_new),
          title: tr('Account & Nicknames'),
          value: network.nicknamePage,
          description: Text(
            tr(
              'Opens your account at {site}, where nicknames are '
              'registered.',
              {'site': host},
            ),
          ),
          onTap: () => unawaited(openLink(Uri.parse(network.nicknamePage))),
        ),
      ],
    );
  }

  Future<void> _showTextDialog({
    required final String title,
    required final String hint,
    required final String? value,
    required final void Function(String value) save,
    final bool obscure = false,
    final String? Function(String value)? problem,
  }) async {
    final textController = TextEditingController(text: value ?? '');
    final newText = await showDialog<String>(
      context: context,
      builder: (final context) => ListenableBuilder(
        listenable: textController,
        builder: (final context, _) {
          final error = problem?.call(textController.text.trim());
          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: textController,
              obscureText: obscure,
              decoration: InputDecoration(hintText: hint, errorText: error),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('Cancel')),
              ),
              TextButton(
                onPressed: error != null
                    ? null
                    : () => Navigator.of(context).pop(textController.text),
                child: Text(tr('Save')),
              ),
            ],
          );
        },
      ),
    );
    if (newText != null) {
      setState(() => save(newText.trim()));
    }
  }

  /// Makes [server] the one this client talks to, `null` for none.
  void _selectServer(final PairedPeer? server) {
    setState(() => _settings.serverId = server?.id);
    widget.onReset?.call();
  }

  /// Lets the user put the journal of Elite Dangerous somewhere else than in
  /// the default directory of the platform.
  Future<void> _showJournalDirectoryDialog(final BuildContext context) async {
    final textController = TextEditingController(
      text: _settings.journalDirOverride ?? '',
    );
    final newPath = await showDialog<String>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(tr('Override Journal Directory')),
        content: TextField(
          controller: textController,
          decoration: InputDecoration(hintText: tr('Leave empty for defaults')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(textController.text),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    if (newPath != null) {
      setState(() {
        _settings.journalDirOverride = newPath.trim();
      });
    }
  }
}

/// A dropdown for a preference. It uses the width it is given instead of the
/// width of its content, which would take the room of the title next to it.
class _PreferenceDropdown<T> extends StatelessWidget {
  const _PreferenceDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    required this.items,
  });

  final T? value;
  final ValueChanged<T?>? onChanged;
  final List<DropdownMenuItem<T>> items;

  bool get enabled => onChanged != null;

  @override
  Widget build(final BuildContext context) {
    final lit = HudRow.isLit(context);
    return DropdownButton<T>(
      underline: const SizedBox.shrink(),
      isDense: true,
      isExpanded: true,
      value: value,
      onChanged: onChanged,
      items: items,
      // Black on a lit row; the list which opens keeps its colours.
      iconEnabledColor: lit ? HudRow.onLit : null,
      selectedItemBuilder: lit
          ? (context) => [
              for (final item in items)
                DefaultTextStyle.merge(
                  style: const TextStyle(color: HudRow.onLit),
                  child: item.child,
                ),
            ]
          : null,
    );
  }
}

/// One preference in the list: an icon, a title, a description or a value and,
/// maybe, a control to change it.
///
/// The control sits to the right of the text as long as that leaves the text
/// wide enough. On a phone, where it does not, the control gets a line of its
/// own below the text.
/// The icon of a commander check: a warning while data is held back.
Widget _matchIcon(final CommanderMatch match) => switch (match) {
  CommanderMatch.match => const Icon(Icons.verified_user_outlined),
  CommanderMatch.mismatch || CommanderMatch.unverifiable => const Icon(
    Icons.warning_amber_rounded,
    color: Colors.amber,
  ),
  _ => const Icon(Icons.person_search_outlined),
};

/// What a commander check found, in the colour of a warning if it holds data
/// back, above what the setting is about.
class _MatchNote extends StatelessWidget {
  const _MatchNote({
    required this.match,
    required this.text,
    required this.hint,
  });

  final CommanderMatch match;
  final String text;
  final String hint;

  @override
  Widget build(final BuildContext context) {
    final warn =
        match == CommanderMatch.mismatch ||
        match == CommanderMatch.unverifiable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          key: const ValueKey('commander-match'),
          style: warn
              ? const TextStyle(
                  color: Colors.amber,
                  fontWeight: FontWeight.bold,
                )
              : null,
        ),
        const SizedBox(height: 2),
        Text(hint),
      ],
    );
  }
}

/// The name of [scheme] in the preferences.
String hudSchemeName(final HudScheme scheme) => switch (scheme) {
  HudScheme.game => tr('As in the game'),
  HudScheme.orange => tr('Elite orange'),
  HudScheme.green => tr('Green'),
  HudScheme.blue => tr('Blue'),
  HudScheme.white => tr('White'),
  HudScheme.cyan => tr('Cyan'),
  HudScheme.magenta => tr('Magenta'),
  HudScheme.purple => tr('Purple'),
  HudScheme.brown => tr('Brown'),
};

/// The schemes as the preferences offer them: the game's first, the others
/// by their name in the language of the app.
List<HudScheme> hudSchemesInOrder() => [
  HudScheme.game,
  ...HudScheme.values.where((s) => s != HudScheme.game).toList()
    ..sort((a, b) => hudSchemeName(a).compareTo(hudSchemeName(b))),
];

/// What of the journal goes to Inara, a switch for each kind of event in as
/// many columns as fit, with one for all of them first.
class _InaraTopics extends StatelessWidget {
  const _InaraTopics({
    required this.off,
    required this.enabled,
    required this.onChanged,
  });

  final Set<InaraTopic> off;

  /// Whether sending is on at all: else the switches only show the choice.
  final bool enabled;
  final ValueChanged<Set<InaraTopic>> onChanged;

  static String? _hint(final InaraTopic topic) => switch (topic) {
    InaraTopic.credits => tr('At the start of a session'),
    InaraTopic.combat => tr('Names the commanders you fought'),
    InaraTopic.friends => tr('Inara sends them a friend request'),
    _ => null,
  };

  @override
  Widget build(final BuildContext context) => LayoutBuilder(
    builder: (final BuildContext context, final BoxConstraints constraints) {
      final columns = (constraints.maxWidth / 260).floor().clamp(1, 4);
      final width = constraints.maxWidth / columns;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HudFilterToggle(
              key: const ValueKey('inara-topic-all'),
              label: tr('Send all'),
              value: off.isEmpty,
              onChanged: enabled
                  ? (final bool all) =>
                        onChanged(all ? const {} : InaraTopic.values.toSet())
                  : null,
            ),
            Wrap(
              children: [
                for (final topic in InaraTopic.values)
                  SizedBox(
                    width: width,
                    child: HudFilterToggle(
                      key: ValueKey('inara-topic-${topic.name}'),
                      label: tr(topic.label),
                      hint: _hint(topic),
                      value: !off.contains(topic),
                      onChanged: enabled
                          ? (final bool on) => onChanged(
                              on ? ({...off}..remove(topic)) : {...off, topic},
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

/// Imports the systems the game lists as visited from the Frontier
/// Companion API, at most once a day, see [FrontierVisitedStars].
class _FrontierVisitedSystems extends StatelessWidget {
  const _FrontierVisitedSystems();

  @override
  Widget build(final BuildContext context) {
    final visited = FrontierVisitedStars();
    unawaited(visited.load());
    return ListenableBuilder(
      listenable: Listenable.merge([visited, FrontierAuth()]),
      builder: (context, _) {
        final loggedIn =
            FrontierAuth().state.status == FrontierAuthStatus.loggedIn;
        final last = visited.last;
        final requested = visited.requestedAt;
        final next = visited.nextImport;
        final checked = visited.checkedAt;
        return _SettingTile(
          key: const ValueKey('frontier-visited-systems'),
          leading: const Icon(Icons.travel_explore),
          title: tr('Import visited systems'),
          value: last == null
              ? tr('Never imported')
              : tr('{count} systems on {date}', {
                  'count': last.systems,
                  'date': formatDateTime(last.at),
                }),
          wrapValue: true,
          description: Text(
            [
              tr(
                'Asks Frontier for the systems the game lists as visited, '
                'also those of before the journals on this computer, and adds '
                'them to the galaxy map. Frontier may take a few minutes to '
                'prepare the list; E.D.N.A. asks again until it is there. '
                'Once a day at most.',
              ),
              if (last != null)
                tr('{count} of them were not in the journals.', {
                  'count': last.newSystems,
                }),
              if (requested != null)
                tr('Asked on {date}, last checked on {checked}.', {
                  'date': formatDateTime(requested),
                  'checked': formatDateTime(checked ?? requested),
                })
              else if (next != null)
                tr('Again from {date}.', {'date': formatDateTime(next)}),
              if (visited.problem case final problem?) tr(problem),
              if (!loggedIn) tr('Log in at Frontier first'),
            ].join('\n'),
          ),
          trailing: visited.busy || requested != null
              ? const EliteLoader(size: 20)
              : null,
          onTap: loggedIn && visited.canImport
              ? () => unawaited(visited.start())
              : null,
        );
      },
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    super.key,
    this.leading,
    required this.title,
    this.titleSuffix,
    this.description,
    this.value,
    this.wrapValue = false,
    this.trailing,
    this.trailingTooltip,
    this.onTap,
    this.trailingWidth = _maxTrailingWidth,
  });

  /// How wide [trailing] may be beside the text: more than the default for
  /// controls whose values need it.
  final double trailingWidth;

  final Widget? leading;
  final String title;
  final Widget? titleSuffix;
  final Widget? description;

  /// A text showing the current value, for preferences which are changed on
  /// another screen, like a directory or the address of a server.
  final String? value;
  final bool wrapValue;
  final Widget? trailing;
  final String? trailingTooltip;
  final VoidCallback? onTap;

  /// Text and control side by side need at least this much width: the control
  /// about 150, an icon 24 and the text should still be worth reading.
  static const double _minWidthSideBySide = 440;
  static const double _maxTrailingWidth = 150;

  @override
  Widget build(final BuildContext context) {
    // As in the game, selecting the row works its control: flips a toggle,
    // opens a dropdown, presses a button.
    final trailing = this.trailing;
    Widget? control = trailing;
    var onTap = this.onTap;
    if (onTap == null && trailing is HudToggle) {
      final onChanged = trailing.onChanged;
      if (onChanged != null) onTap = () => onChanged(!trailing.value);
    } else if (onTap == null && trailing != null && _canActivate(trailing)) {
      FocusNode? around;
      // The row is the one stop for the keys.
      control = Focus(
        canRequestFocus: false,
        skipTraversal: true,
        descendantsAreTraversable: false,
        child: Builder(
          builder: (final context) {
            around = Focus.of(context);
            return trailing;
          },
        ),
      );
      onTap = () => _activate(around);
    }
    if (control != null && trailingTooltip != null) {
      control = Tooltip(message: trailingTooltip!, child: control);
    }

    return LayoutBuilder(
      builder: (final context, final constraints) {
        final sideBySide =
            control != null &&
            constraints.maxWidth >=
                _minWidthSideBySide + trailingWidth - _maxTrailingWidth;
        return HudRow(
          onTap: onTap,
          child: Builder(
            builder: (final context) {
              final body = _body(context, control, sideBySide);
              // The value of a preference, a directory for example, rarely
              // fits into one line: a long press shows all of it.
              return value == null || wrapValue
                  ? body
                  : Tooltip(message: value!, child: body);
            },
          ),
        );
      },
    );
  }

  /// Whether [control] is one enabled control which the row can work.
  static bool _canActivate(final Widget control) => switch (control) {
    _PreferenceDropdown(:final enabled) => enabled,
    ButtonStyleButton(:final enabled) => enabled,
    IconButton(:final onPressed) => onPressed != null,
    _ => false,
  };

  /// Works the control in [around] the way its keyboard shortcut would.
  static void _activate(final FocusNode? around) {
    final target = around?.descendants
        .where((node) => node.canRequestFocus && node.context != null)
        .firstOrNull;
    if (target == null) return;
    Actions.maybeInvoke(target.context!, const ActivateIntent());
  }

  Widget _body(
    final BuildContext context,
    final Widget? control,
    final bool sideBySide,
  ) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final lit = HudRow.isLit(context);

    final heading = Text(
      title,
      style: textTheme.titleMedium?.copyWith(
        fontSize: EdnaTheme.fontLarge,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: lit ? HudRow.onLit : EdnaTheme.textHighEmphasis,
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titleSuffix == null)
          heading
        else
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [heading, titleSuffix!],
          ),
        if (value != null) ...[
          const SizedBox(height: 2),
          Text(
            value!,
            maxLines: wrapValue ? null : 1,
            overflow: wrapValue ? TextOverflow.visible : TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              color: lit ? HudRow.onLit : EdnaTheme.orange,
            ),
          ),
        ],
        if (description != null) ...[
          const SizedBox(height: 4),
          DefaultTextStyle(
            style: textTheme.bodySmall!.copyWith(
              color: lit ? HudRow.onLit : theme.colorScheme.onSurfaceVariant,
            ),
            child: description!,
          ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (leading != null) ...[
                IconTheme(
                  data: IconTheme.of(context).copyWith(
                    color: lit
                        ? HudRow.onLit
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  child: leading!,
                ),
                const SizedBox(width: 16),
              ],
              Expanded(child: text),
              // Opens a dialog: says so, the way the cockpit's menus do.
              if (onTap != null && control == null) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right,
                  color: lit ? HudRow.onLit : EdnaTheme.label,
                ),
              ],
              if (sideBySide) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: trailingWidth),
                  child: control,
                ),
              ],
            ],
          ),
          // On its own line the control keeps to the right edge, where it
          // sits beside the text on wider screens; dropdowns still take the
          // whole width.
          if (control != null && !sideBySide) ...[
            const SizedBox(height: 8),
            Align(alignment: AlignmentDirectional.centerEnd, child: control),
          ],
        ],
      ),
    );
  }
}

/// Said where logins, keys and tokens are entered, and only if no credential
/// store of the system can be reached: what is entered is kept for this run
/// only, see [Secrets].
/// How the display of the X52 is doing; how to give E.D.N.A. access to it
/// where it has none.
/// How the devices are doing, and what to do about it: the texts for each
/// status, and the command which gives E.D.N.A. access, for its detail.
class _LightsState extends StatelessWidget {
  const _LightsState({
    required this.name,
    required this.lights,
    required this.ready,
    required this.noDriver,
    required this.notFound,
    required this.noAccess,
    required this.command,
  });

  /// What the keys of its widgets start with.
  final String name;
  final DeviceLights<LightDevice> lights;
  final String ready, noDriver, notFound, noAccess;
  final String Function(String? detail) command;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    final status = lights.status;
    final (icon, color, text) = switch (status) {
      // Not yet asked: the switch was just turned on.
      LightStatus.off || LightStatus.unsupported => (null, null, ''),
      LightStatus.ready => (Icons.check_circle_outline, EdnaTheme.ok, ready),
      LightStatus.noDriver => (
        Icons.extension_off_outlined,
        EdnaTheme.warn,
        noDriver,
      ),
      LightStatus.notFound => (Icons.usb_off, EdnaTheme.warn, notFound),
      LightStatus.noAccess => (Icons.lock_outline, EdnaTheme.warn, noAccess),
      LightStatus.failed => (
        Icons.error_outline,
        EdnaTheme.warn,
        tr('The lights cannot be set: {reason}', {'reason': lights.detail}),
      ),
    };
    if (icon == null) return const SizedBox.shrink();
    final help = status == LightStatus.noAccess ? command(lights.detail) : null;
    return Padding(
      key: ValueKey('$name-state-${status.name}'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
            ],
          ),
          if (help != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              color: Colors.black26,
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      help,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontFamilyFallback: const ['DejaVu Sans Mono'],
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('$name-copy-command'),
                    tooltip: tr('Copy'),
                    icon: const Icon(Icons.copy),
                    onPressed: () =>
                        unawaited(Clipboard.setData(ClipboardData(text: help))),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _X52State extends StatelessWidget {
  const _X52State({required this.display});

  final X52Display display;

  static const String _setup =
      "sudo tee /etc/udev/rules.d/60-edna-x52.rules <<'EOF'\n"
      '$x52UdevRule\n'
      'EOF\n'
      'sudo udevadm control --reload-rules\n'
      'sudo udevadm trigger --subsystem-match=usb';

  @override
  Widget build(final BuildContext context) {
    // Not yet asked: the switch was just turned on.
    if (display.status == X52Status.off) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final (icon, color, text, help) = switch (display.status) {
      X52Status.ready => (
        Icons.check_circle_outline,
        EdnaTheme.ok,
        tr('Connected: {name}', {'name': display.detail}),
        false,
      ),
      X52Status.noAccess => (
        Icons.lock_outline,
        EdnaTheme.warn,
        tr(
          'An X52 is connected, but E.D.N.A. may not write to it. Give the '
          'user at the computer access with a udev rule:',
        ),
        true,
      ),
      X52Status.failed => (
        Icons.error_outline,
        EdnaTheme.warn,
        tr('The display cannot be written: {reason}', {
          'reason': display.detail,
        }),
        false,
      ),
      X52Status.off || X52Status.notFound || X52Status.unsupported => (
        Icons.usb_off,
        EdnaTheme.warn,
        tr(
          'No X52 found. Connect it. If it is connected, E.D.N.A. may not '
          'see or use it: give the user at the computer access with a udev '
          'rule:',
        ),
        true,
      ),
    };
    return Padding(
      key: ValueKey('x52-state-${display.status.name}'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
            ],
          ),
          if (help) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              color: Colors.black26,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SelectableText(
                      _setup,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontFamilyFallback: const ['DejaVu Sans Mono'],
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('x52-copy-udev'),
                    tooltip: tr('Copy'),
                    icon: const Icon(Icons.copy),
                    onPressed: () => unawaited(
                      Clipboard.setData(ClipboardData(text: _setup)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Then unplug the X52 and plug it in again. The .deb and .rpm '
                'packages of E.D.N.A. bring this rule along; the Flatpak '
                'cannot.',
              ),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _NoCredentialStore extends StatelessWidget {
  const _NoCredentialStore();

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: Secrets.instance,
    builder: (final context, _) => !Secrets.instance.unavailable
        ? const SizedBox.shrink()
        : Padding(
            key: const ValueKey('prefs-no-credential-store'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_open_outlined, size: 18, color: EdnaTheme.warn),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr(
                      'No credential store of the system can be reached '
                      '(on Linux: a keyring such as GNOME Keyring, KWallet or '
                      'KeePassXC). Logins, API keys and tokens are kept until '
                      'E.D.N.A. closes, never in plain text.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
  );
}

/// Whether the state [keys] of the Dark Mount's display keys is what the
/// state of its [lights] tells already, shown above it: no keyboard, or no
/// right to write to it. Said once is enough.
@visibleForTesting
bool darkMountToldByLights(
  final DarkMountStatus keys,
  final LightStatus lights,
) => switch (keys) {
  DarkMountStatus.notFound => lights == LightStatus.notFound,
  DarkMountStatus.noAccess => lights == LightStatus.noAccess,
  _ => false,
};
