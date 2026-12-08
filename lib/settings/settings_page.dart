import 'dart:async' show unawaited;

import 'package:edna/app_settings.dart';
import 'package:edna/app_mode.dart';
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/frontier/frontier_oauth.dart' show frontierBuiltInClientId;
import 'package:edna/inara/inara.dart' show Inara;
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/network/pairing.dart' show serverConnectionIssue;
import 'package:edna/network/trust.dart' show EdnaTrust, PairedPeer;
import 'package:edna/settings/frontier_account_tile.dart';
import 'package:edna/settings/pairing_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:settings_ui/settings_ui.dart'
    show CustomSettingsTile, SettingsList, SettingsSection, SettingsThemeData;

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

class SettingsPage extends StatefulWidget {
  final VoidCallback? onReset;
  const SettingsPage({super.key, this.onReset});

  @override
  State<StatefulWidget> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _settings = EdnaAppSettings();
  final _playerJournal = PlayerJournal();

  /// What the current operation mode does, in one line.
  String _modeDescription(final EdnaAppMode mode) {
    switch (mode) {
      case EdnaAppMode.dummy:
        return 'Shows example data without Elite Dangerous';
      case EdnaAppMode.server:
        return 'Reads the journal and presses keys in Elite Dangerous';
      case EdnaAppMode.client:
        return 'Shows the journal of the server and sends key presses to it';
    }
  }

  @override
  Widget build(final BuildContext context) {
    // Modes this device can actually run: more than one only on desktop, where
    // the mode can be chosen. Otherwise the picker would be a dead control.
    final selectableModes = EdnaAppMode.values
        .where((final EdnaAppMode mode) => mode.isSupportedOnCurrentPlatform)
        .toList();

    // Determine string names of UI locales to make language more readable.
    String getDisplayLanguage(final Locale locale) {
      if (locale.languageCode == 'en') return 'English';
      if (locale.languageCode == 'de') return 'Deutsch';
      return locale.languageCode.toUpperCase();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Preferences'),
        centerTitle: true,
        actions: [
          // Re-reads the journal, which only instances reading it have. A client
          // keeps its connection to the server up by itself, reconnecting every
          // few seconds - a restart would only drop what the server just sent.
          if (widget.onReset != null && _settings.mode != EdnaAppMode.client)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Reset and restart event source',
              onPressed: widget.onReset,
            ),
        ],
      ),
      body: SettingsList(
        // Give it a more modern, slightly lighter look relying on Material3 defaults.
        lightTheme: const SettingsThemeData(
          settingsListBackground: Colors.transparent,
          settingsSectionBackground: Colors.transparent,
          dividerColor: Colors.black12,
        ),
        darkTheme: const SettingsThemeData(
          settingsListBackground: Colors.transparent,
          settingsSectionBackground: Colors.transparent,
          dividerColor: Colors.white10,
        ),
        sections: [
          SettingsSection(
            title: const Text('Appearance'),
            tiles: <CustomSettingsTile>[
              CustomSettingsTile(
                child: _SettingTile(
                  leading: const Icon(Icons.language_outlined),
                  title: 'Language',
                  description: const Text('Choose the app display language'),
                  trailing: _PreferenceDropdown<Locale>(
                    value:
                        AppLocalizations.supportedLocales.contains(
                          _settings.locale,
                        )
                        ? _settings.locale
                        : null,
                    onChanged: (final Locale? newValue) {
                      if (newValue != null) {
                        setState(() => _settings.locale = newValue);
                      }
                    },
                    items: AppLocalizations.supportedLocales
                        .map<DropdownMenuItem<Locale>>(
                          (final Locale value) => DropdownMenuItem<Locale>(
                            value: value,
                            child: Text(getDisplayLanguage(value)),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
              CustomSettingsTile(
                child: _SettingTile(
                  leading: const Icon(Icons.color_lens_outlined),
                  title: 'Theme',
                  description: const Text('Toggle light or dark mode'),
                  trailing: _PreferenceDropdown<ThemeMode>(
                    value: _settings.themeMode,
                    onChanged: (final ThemeMode? newThemeMode) {
                      if (newThemeMode != null) {
                        setState(() => _settings.themeMode = newThemeMode);
                      }
                    },
                    items: const <DropdownMenuItem<ThemeMode>>[
                      DropdownMenuItem<ThemeMode>(
                        value: ThemeMode.system,
                        child: Text(
                          'Device Default',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                      DropdownMenuItem<ThemeMode>(
                        value: ThemeMode.light,
                        child: Text(
                          'Light',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                      DropdownMenuItem<ThemeMode>(
                        value: ThemeMode.dark,
                        child: Text(
                          'Dark',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SettingsSection(
            title: const Text('Behavior'),
            tiles: [
              CustomSettingsTile(
                child: ListenableBuilder(
                  listenable: EdnaTrust(),
                  builder: (final context, _) => _SettingTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: 'Device Name',
                    value:
                        EdnaTrust().deviceName +
                        (EdnaTrust().hasChosenName ? '' : ' (default)'),
                    description: const Text(
                      'How this device is shown on the devices it is paired '
                      'with. Leave empty to use the name of the device.',
                    ),
                    onTap: () => _showTextDialog(
                      title: 'Device Name',
                      hint: 'Name of this device',
                      value: EdnaTrust().hasChosenName
                          ? EdnaTrust().deviceName
                          : '',
                      save: (final name) =>
                          unawaited(EdnaTrust().renameDevice(name)),
                    ),
                  ),
                ),
              ),
              if (selectableModes.length > 1)
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.settings_suggest_outlined),
                    title: 'Operation Mode',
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
                ),
              if (_settings.mode == EdnaAppMode.client)
                CustomSettingsTile(
                  child: ListenableBuilder(
                    listenable: serverConnectionIssue,
                    builder: (final context, _) => _SettingTile(
                      leading: const Icon(Icons.wifi_find_outlined),
                      title: 'E.D.N.A Servers',
                      description: Text(
                        serverConnectionIssue.value ??
                            'Servers are paired once and then trusted by '
                                'their certificate. Tap a server to use it.',
                      ),
                    ),
                  ),
                ),
              if (_settings.mode == EdnaAppMode.client)
                CustomSettingsTile(
                  child: PairedServersList(
                    selectedId: _settings.serverId,
                    onSelected: _selectServer,
                  ),
                ),
              if (_settings.mode == EdnaAppMode.server)
                const CustomSettingsTile(
                  child: _SettingTile(
                    leading: Icon(Icons.devices_outlined),
                    title: 'Paired Devices',
                    description: Text(
                      'Only paired devices can connect to this server.',
                    ),
                  ),
                ),
              if (_settings.mode == EdnaAppMode.server)
                const CustomSettingsTile(child: PairedClientsList()),
              // A client reads the journal of the server, not of this machine.
              if (_settings.mode != EdnaAppMode.client)
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: 'Player Journal Location',
                    value: _settings.journalDirOverride?.isNotEmpty == true
                        ? _settings.journalDirOverride!
                        : PlayerJournal.localJournalPath()?.path ?? 'Not found',
                    description: _journalStatus(context),
                    onTap: () => _showJournalDirectoryDialog(context),
                  ),
                ),
            ],
          ),
          // The login is done here; servers perform it, clients ask them to.
          if (_settings.mode != EdnaAppMode.dummy)
            SettingsSection(
              title: const Text('Frontier Account'),
              tiles: const [CustomSettingsTile(child: FrontierAccountTile())],
            ),
          // Only a server instance talks to Frontier, see `FrontierAuth`. Its
          // settings rarely need a change, so they are only shown to experts.
          if (_settings.mode == EdnaAppMode.server && _settings.expertMode)
            SettingsSection(
              title: const Text('Frontier Login'),
              tiles: [
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: 'Client Id',
                    value: _frontierClientId.isEmpty
                        ? 'Not configured'
                        : _frontierClientId,
                    description: const Text(
                      'E.D.N.A. logs players into Frontier on this machine: '
                      'they enter their Frontier account in a browser, this '
                      'instance receives the answer. Empty uses the client id '
                      'built into E.D.N.A.',
                    ),
                    onTap: () => _showTextDialog(
                      title: 'Frontier Client Id',
                      hint: 'Id issued by the Frontier Auth service',
                      value: _settings.frontierClientId,
                      save: (final String value) =>
                          _settings.frontierClientId = value,
                    ),
                  ),
                ),
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.key_outlined),
                    title: 'Client Secret',
                    value: _settings.frontierClientSecret.isEmpty
                        ? 'None, E.D.N.A. logs in without one'
                        : 'Configured',
                    description: const Text(
                      'Only needed for client ids which require one. It never '
                      'leaves this machine.',
                    ),
                    onTap: () => _showTextDialog(
                      title: 'Frontier Client Secret',
                      hint: 'Leave empty to log in without a secret',
                      value: _settings.frontierClientSecret,
                      obscure: true,
                      save: (final String value) =>
                          _settings.frontierClientSecret = value,
                    ),
                  ),
                ),
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.link_outlined),
                    title: 'Redirect URI',
                    value:
                        FrontierAuth().redirectUri ??
                        'Not reachable until the server runs',
                    description: const Text(
                      'Where Frontier sends the player back to: HTTPS with the '
                      'self-signed certificate of E.D.N.A. Register this '
                      'address for your client id there. Change it only if you '
                      'registered another HTTPS address.',
                    ),
                    onTap: () => _showTextDialog(
                      title: 'Frontier Redirect URI',
                      hint:
                          'Empty to use the address of this server on localhost',
                      value: _settings.frontierRedirectUri,
                      save: (final String value) =>
                          _settings.frontierRedirectUri = value,
                    ),
                  ),
                ),
              ],
            ),
          // Only a server instance reads the journal and is therefore the one
          // which reports it to inara.cz, see `Inara`.
          if (_settings.mode == EdnaAppMode.server)
            SettingsSection(
              title: const Text('Inara'),
              tiles: [
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.hub_outlined),
                    title: 'API Key',
                    value: _settings.inaraApiKey?.isNotEmpty == true
                        ? 'Configured'
                        : 'Not configured',
                    description: const Text(
                      'inara.cz hands out an API key on the account page '
                      'there. E.D.N.A. asks and reports with that key - it has '
                      'nothing to do with the Frontier login above. Without a '
                      'key nothing is fetched and nothing is sent.',
                    ),
                    onTap: () => _showTextDialog(
                      title: 'Inara API Key',
                      hint: 'Key from your account page at inara.cz',
                      value: _settings.inaraApiKey,
                      obscure: true,
                      save: (final String value) {
                        _settings.inaraApiKey = value;
                        unawaited(Inara().refreshProfile());
                      },
                    ),
                  ),
                ),
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.upload_outlined),
                    title: 'Send Data to Inara',
                    description: const Text(
                      'Hands the jumps, dockings, ranks and statistics of the '
                      'journal over to inara.cz, in batches of at most one '
                      'request per minute. Off until you say otherwise.',
                    ),
                    trailing: Switch(
                      value: _settings.inaraSendData,
                      onChanged: (final bool enabled) => setState(() {
                        _settings.inaraSendData = enabled;
                      }),
                    ),
                  ),
                ),
                CustomSettingsTile(
                  child: ListenableBuilder(
                    listenable: Inara(),
                    builder: (final BuildContext context, final Widget? _) =>
                        _SettingTile(
                          leading: const Icon(Icons.person_search_outlined),
                          title: 'Inara Profile',
                          value:
                              Inara().profile ??
                              Inara().profileError ??
                              'Not asked yet',
                          description: const Text(
                            'What inara.cz knows about the commander of '
                            'this journal. Tap to ask again - an answer is '
                            'kept for ten minutes.',
                          ),
                          onTap: () => unawaited(Inara().refreshProfile()),
                        ),
                  ),
                ),
              ],
            ),
          // Expert mode only reveals the Frontier login, which only a server
          // performs: for clients and dummies the switch would do nothing.
          if (_settings.mode == EdnaAppMode.server)
            SettingsSection(
              title: const Text('Expert'),
              tiles: [
                CustomSettingsTile(
                  child: _SettingTile(
                    leading: const Icon(Icons.engineering_outlined),
                    title: 'Expert Settings',
                    description: const Text(
                      'Shows the settings which rarely need a change, like the '
                      'Frontier login of a server.',
                    ),
                    trailing: Switch(
                      value: _settings.expertMode,
                      onChanged: (final bool enabled) => setState(() {
                        _settings.expertMode = enabled;
                      }),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// The row which tells whether the journal of the player is being read.
  /// The client id logins are made with: the configured one or the one built
  /// into E.D.N.A., see `frontierBuiltInClientId`.
  String get _frontierClientId => _settings.frontierClientId?.isNotEmpty == true
      ? _settings.frontierClientId!
      : frontierBuiltInClientId;

  Widget _journalStatus(final BuildContext context) {
    final online = _playerJournal.status.online;
    final color = online ? Colors.green : Colors.grey;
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
            online ? 'Player Journal is Online' : 'Player Journal is Offline',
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
  Future<void> _showTextDialog({
    required final String title,
    required final String hint,
    required final String? value,
    required final void Function(String value) save,
    final bool obscure = false,
  }) async {
    final textController = TextEditingController(text: value ?? '');
    final newText = await showDialog<String>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: textController,
          obscureText: obscure,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(textController.text),
            child: const Text('Save'),
          ),
        ],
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
        title: const Text('Override Journal Directory'),
        content: TextField(
          controller: textController,
          decoration: const InputDecoration(
            hintText: 'Leave empty for defaults',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(textController.text),
            child: const Text('Save'),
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
    required this.value,
    required this.onChanged,
    required this.items,
  });

  final T? value;
  final ValueChanged<T?>? onChanged;
  final List<DropdownMenuItem<T>> items;

  @override
  Widget build(final BuildContext context) {
    return DropdownButton<T>(
      underline: const SizedBox.shrink(),
      isDense: true,
      isExpanded: true,
      value: value,
      onChanged: onChanged,
      items: items,
    );
  }
}

/// One preference in the list: an icon, a title, a description or a value and,
/// maybe, a control to change it.
///
/// The control sits to the right of the text as long as that leaves the text
/// wide enough. On a phone, where it does not, the control gets a line of its
/// own below the text.
class _SettingTile extends StatelessWidget {
  const _SettingTile({
    this.leading,
    required this.title,
    this.description,
    this.value,
    this.trailing,
    this.trailingTooltip,
    this.onTap,
  });

  final Widget? leading;
  final String title;
  final Widget? description;

  /// A text showing the current value, for preferences which are changed on
  /// another screen, like a directory or the address of a server.
  final String? value;
  final Widget? trailing;
  final String? trailingTooltip;
  final VoidCallback? onTap;

  /// Text and control side by side need at least this much width: the control
  /// about 150, an icon 24 and the text should still be worth reading.
  static const double _minWidthSideBySide = 440;
  static const double _maxTrailingWidth = 150;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        if (value != null) ...[
          const SizedBox(height: 2),
          Text(
            value!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (description != null) ...[
          const SizedBox(height: 4),
          DefaultTextStyle(
            style: textTheme.bodySmall!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            child: description!,
          ),
        ],
      ],
    );

    Widget? control = trailing;
    if (control != null && trailingTooltip != null) {
      control = Tooltip(message: trailingTooltip!, child: control);
    }

    return LayoutBuilder(
      builder: (final context, final constraints) {
        final sideBySide =
            control != null && constraints.maxWidth >= _minWidthSideBySide;

        final body = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (leading != null) ...[
                    IconTheme(
                      data: IconTheme.of(
                        context,
                      ).copyWith(color: theme.colorScheme.onSurfaceVariant),
                      child: leading!,
                    ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(child: text),
                  if (sideBySide) ...[
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _maxTrailingWidth,
                      ),
                      child: control,
                    ),
                  ],
                ],
              ),
              if (control != null && !sideBySide) ...[
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: control),
              ],
            ],
          ),
        );

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            // The value of a preference, a directory for example, rarely fits
            // into one line: a long press shows all of it.
            child: value == null ? body : Tooltip(message: value!, child: body),
          ),
        );
      },
    );
  }
}
