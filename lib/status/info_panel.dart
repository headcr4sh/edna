import 'package:edna/l10n/dates.dart';
import 'package:edna/debug/debug_view.dart' show DebugView;
import 'package:edna/help/books.dart' show BooksView;
import 'package:edna/help/feedback.dart' show EdnaFeedback;
import 'package:edna/help/links.dart' show LinksView;
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/edna_logo.dart';
import 'package:edna/widgets/hud_navigation.dart' show HudTab, HudTabBar;
import 'package:edna/help/mission.dart' show EdnaMission;
import 'package:edna/help/third_party.dart' show LicensesView;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/ed_server_status/ed_server_status.dart' show ServerStatus;
import 'package:edna/frontier/capi_model.dart' show CapiStatus;
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/network/service_health.dart';
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverConnectionIssue, serverLinkState;
import 'package:edna/network/protocol.dart' show FrontierAuthStatus;
import 'package:edna/player_journal/journal_format.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart' show ednaVersionDisplay;
import 'package:edna/theme/hud_shapes.dart' show HudBorder;
import 'package:edna/theme/hud_fx.dart' show HudAppBar;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:edna/edsm/edsm_journal_upload.dart';
import 'package:edna/eddn/eddn_upload.dart';
import 'package:material_ui/material_ui.dart';

/// What to say about the link to the server, and whether it is up.
typedef ServerLink = ({String text, bool up});

/// [InfoPage] as a screen of its own, opened like the preferences are.
///
/// A bottom navigation bar switches between what E.D.N.A. is and is connected to (the default), the
/// licences - E.D.N.A.'s own and those of what it is built from (see
/// [LicensesView]) -, the links to the ecosystem around it (see [LinksView]),
/// books of the galaxy (see [BooksView]) and what helps debugging (see
/// [DebugView]).
class InfoScreen extends StatefulWidget {
  const InfoScreen({super.key, this.connection, this.initialTab = 0});

  final ServerLink Function()? connection;

  /// 0 for about E.D.N.A., 1 for the licences, 2 for the links, 3 for the books,
  /// 4 for debugging.
  final int initialTab;

  @override
  State<InfoScreen> createState() => _InfoScreenState();
}

class _InfoScreenState extends State<InfoScreen> {
  late int _tab = widget.initialTab;

  @override
  Widget build(final BuildContext context) => Scaffold(
    appBar: HudAppBar(
      child: AppBar(
        title: Text(
          switch (_tab) {
            1 => tr('Licenses'),
            2 => tr('Links'),
            3 => tr('Books'),
            4 => tr('Debug'),
            _ => tr('About'),
          }.toUpperCase(),
        ),
      ),
    ),
    body: IndexedStack(
      index: _tab,
      children: [
        InfoPage(
          connection: widget.connection,
          onShowLinks: () => setState(() => _tab = 2),
        ),
        const LicensesView(),
        const LinksView(),
        const BooksView(),
        const DebugView(),
      ],
    ),
    bottomNavigationBar: HudTabBar(
      key: const ValueKey('info-nav'),
      selected: _tab,
      onSelected: (final i) => setState(() => _tab = i),
      tabs: [
        HudTab(
          key: const ValueKey('info-tab-about'),
          icon: Icons.info_outline,
          label: tr('About'),
        ),
        HudTab(
          key: const ValueKey('info-tab-licenses'),
          icon: Icons.gavel_outlined,
          label: tr('Licenses'),
        ),
        HudTab(
          key: const ValueKey('info-tab-links'),
          icon: Icons.link,
          label: tr('Links'),
        ),
        HudTab(
          key: const ValueKey('info-tab-books'),
          icon: Icons.menu_book_outlined,
          label: tr('Books'),
        ),
        HudTab(
          key: const ValueKey('info-tab-debug'),
          icon: Icons.bug_report_outlined,
          label: tr('Debug'),
        ),
      ],
    ),
  );
}

/// Read-only facts on one page: this app, and in one section all it is
/// connected to - its server, those of the game, the Frontier login, the game. Logging in and out is done in the
/// preferences.
class InfoPage extends StatelessWidget {
  const InfoPage({super.key, this.connection, this.onShowLinks});

  /// Shows the links to the ecosystem, see [EdnaMission].
  final VoidCallback? onShowLinks;

  /// The link to the server, for instances which have one.
  final ServerLink Function()? connection;

  @override
  Widget build(final BuildContext context) {
    final auth = FrontierAuth();
    final session = SessionStorage();
    return ListenableBuilder(
      listenable: Listenable.merge([
        ServerStatus.instance,
        ServiceHealth.instance,
        auth,
        session,
        session.gameVersion,
        serverLinkState,
        serverConnectionIssue,
        EdsmJournalUpload.instance,
        serverEdsmUploadStatus,
        EddnUpload.instance,
        serverEddnUploadStatus,
      ]),
      builder: (final context, _) {
        final status = ServerStatus.instance;
        final troubles = ServiceHealth.instance.troubles;
        // The status of the game servers is shown by itself.
        troubles.remove(ExternalService.edServerStatus);
        final frontierTroubles = {
          for (final e in troubles.entries)
            if (e.key.isFrontier) e.key: e.value,
        };
        final otherTroubles = {
          for (final e in troubles.entries)
            if (!e.key.isFrontier) e.key: e.value,
        };
        final frontier = auth.state;
        final running = session.isGameRunning;
        final mode = kIsWeb ? EdnaAppMode.client : EdnaAppSettings().mode;
        final scheme = Theme.of(context).colorScheme;

        final (Color serverColor, IconData serverIcon) = status.isGood
            ? (EdnaTheme.ok, Icons.cloud_done_outlined)
            : status.isMaintenance
            ? (EdnaTheme.danger, Icons.cloud_off_outlined)
            : (EdnaTheme.warn, Icons.cloud_queue_outlined);

        final (String loginText, Color loginColor) = switch (frontier.status) {
          FrontierAuthStatus.loggedIn => (
            tr('Logged in as {user}', {
              'user': frontier.user ?? tr('<unknown>'),
            }),
            EdnaTheme.ok,
          ),
          FrontierAuthStatus.awaitingLogin => (
            tr('Waiting for the login'),
            EdnaTheme.warn,
          ),
          FrontierAuthStatus.failed => (
            tr('Failed: {reason}', {
              'reason': frontier.message ?? tr('unknown reason'),
            }),
            scheme.error,
          ),
          FrontierAuthStatus.loggedOut => (tr('Not logged in'), Colors.grey),
        };

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _InfoCard(
                  icon: Icons.info_outline,
                  title: 'E.D.N.A.',
                  leading: EdnaLogo(size: 128, color: EdnaTheme.orange),
                  rows: [
                    (tr('Version'), ednaVersionDisplay),
                    (tr('Mode'), _modeName(mode)),
                    if (_formatLine(session.gameVersion.value) case final line?)
                      (tr('Journal format'), line),
                    if (mode == EdnaAppMode.client)
                      (tr('Journal'), tr('Read by the server'))
                    else
                      (
                        tr('Journal'),
                        PlayerJournal.localJournalPath()?.path ??
                            tr('Not found'),
                      ),
                  ],
                ),
                EdnaMission(onShowLinks: onShowLinks),
                const EdnaFeedback(),
                Card(
                  key: const ValueKey('info-connections'),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        EdnaHeading(
                          tr('Connections'),
                          icon: Icons.lan_outlined,
                        ),
                        if (connection?.call() case final link?)
                          _Connection(
                            icon: Icons.dns_outlined,
                            title: tr('E.D.N.A. server'),
                            badge: _Badge(
                              link.text,
                              link.up ? EdnaTheme.ok : EdnaTheme.warn,
                            ),
                          ),
                        _Connection(
                          icon: serverIcon,
                          title: tr('Elite Dangerous servers'),
                          badge: _Badge(
                            tr(status.status ?? 'Unknown'),
                            serverColor,
                          ),
                          rows: [
                            if (status.hasMessage)
                              (tr('Message'), status.message),
                            if (status.lastRefreshed != null)
                              (tr('Checked'), _time(status.lastRefreshed!)),
                            for (final e in frontierTroubles.entries)
                              (e.key.label, _trouble(e.value)),
                            if (!frontierTroubles.containsKey(
                                  ExternalService.capi,
                                ) &&
                                session.capi?.status == CapiStatus.ok)
                              (ExternalService.capi.label, tr('Answers')),
                          ],
                          footnote: frontierTroubles.isEmpty
                              ? null
                              : tr(
                                  'While a service of Frontier does not answer, what '
                                  'E.D.N.A. gets from it - the fleet, the fleet '
                                  'carrier, markets, Galnet - is missing or out of '
                                  'date. That is not a fault of E.D.N.A.',
                                ),
                        ),
                        if (otherTroubles.isNotEmpty)
                          _Connection(
                            key: const ValueKey('info-service-troubles'),
                            icon: Icons.cloud_off_outlined,
                            title: tr('Community services'),
                            badge: _Badge(
                              tr('{n} not answering', {
                                'n': '${otherTroubles.length}',
                              }),
                              EdnaTheme.warn,
                            ),
                            rows: [
                              for (final e in otherTroubles.entries)
                                (e.key.label, _trouble(e.value)),
                            ],
                            footnote: tr(
                              'What E.D.N.A. gets from these services is missing or '
                              'out of date until they answer again. That is not a '
                              'fault of E.D.N.A.',
                            ),
                          ),
                        _Connection(
                          icon: Icons.account_circle_outlined,
                          title: tr('Frontier account'),
                          badge: _Badge(loginText, loginColor),
                          // Only a server instance logs in and out, see the preferences.
                          footnote: mode == EdnaAppMode.server
                              ? tr('Log in and out in the preferences.')
                              : null,
                        ),
                        _Connection(
                          icon: Icons.sports_esports_outlined,
                          title: tr('Game'),
                          badge: _Badge(
                            running ? tr('Running') : tr('Not running'),
                            running ? EdnaTheme.ok : Colors.grey,
                          ),
                          rows: [
                            if (running)
                              (
                                tr('Version'),
                                session.gameVersion.value ?? tr('Unknown'),
                              ),
                            if (session.commander != null)
                              (tr('Commander'), session.commander!.name),
                            if (running && session.location?.starsystem != null)
                              (tr('System'), session.location!.starsystem!),
                          ],
                        ),
                        if (_edsmStatus() case final upload?)
                          _Connection(
                            icon: Icons.route_outlined,
                            title: tr('EDSM travel log'),
                            badge: upload.enabled
                                ? _Badge(
                                    _edsmResultText(upload.result),
                                    _edsmResultColor(upload.result),
                                  )
                                : _Badge(tr('Off'), Colors.grey),
                            rows: [
                              if (upload.enabled)
                                (tr('Waiting'), '${upload.queued}'),
                              if (upload.enabled)
                                (tr('Sent'), '${upload.sent}'),
                              if (upload.at != null)
                                (tr('Last try'), _time(upload.at!)),
                            ],
                            footnote: tr(
                              'Switch it on and off in the preferences of the server.',
                            ),
                          ),
                        if (_eddnStatus() case final upload?)
                          _Connection(
                            icon: Icons.hub_outlined,
                            title: 'EDDN',
                            badge: upload.enabled
                                ? _Badge(
                                    _eddnResultText(upload.result),
                                    _eddnResultColor(upload.result),
                                  )
                                : _Badge(tr('Off'), Colors.grey),
                            rows: [
                              if (upload.enabled)
                                (tr('Waiting'), '${upload.queued}'),
                              if (upload.enabled)
                                (tr('Sent'), '${upload.sent}'),
                              if (upload.refused > 0)
                                (tr('Refused'), '${upload.refused}'),
                              if (upload.at != null)
                                (tr('Last try'), _time(upload.at!)),
                            ],
                            footnote: tr(
                              'Switch it on and off in the preferences of the server.',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// How the format of the journal compares with what E.D.N.A. knows, see
  /// [journalFormatOf]; `null` while no game version is known.
  static String? _formatLine(final String? gameVersion) =>
      switch (journalFormatOf(gameVersion)) {
        JournalFormat.supported => tr('Game {version}, supported', {
          'version': gameVersion!.trim(),
        }),
        JournalFormat.outdated => tr('Game {version}, older than supported', {
          'version': gameVersion!.trim(),
        }),
        JournalFormat.newer => tr('Game {version}, newer than tested', {
          'version': gameVersion!.trim(),
        }),
        JournalFormat.unknown => null,
      };

  static String _modeName(final EdnaAppMode mode) => switch (mode) {
    EdnaAppMode.server => tr('Server'),
    EdnaAppMode.client => tr('Client'),
  };

  static String _time(final DateTime t) => formatClock(t);

  static String _trouble(final ServiceTrouble t) => tr(
    'Not answering since {time}: {reason}',
    {'time': _time(t.since), 'reason': t.reason},
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    this.rows = const [],
    this.leading,
  });

  final IconData icon;
  final String title;

  /// Shown left of the rest, such as a logo.
  final Widget? leading;
  final List<(String, String)> rows;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: leading == null
            ? _details(theme)
            : LayoutBuilder(
                // Beside the details where there is room for both, else
                // above them.
                builder: (final context, final box) => box.maxWidth >= 480
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          leading!,
                          const SizedBox(width: 16),
                          Expanded(child: _details(theme)),
                        ],
                      )
                    : Column(
                        children: [
                          leading!,
                          const SizedBox(height: 12),
                          _details(theme),
                        ],
                      ),
              ),
      ),
    );
  }

  Widget _details(final ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [Expanded(child: EdnaHeading(title, icon: icon))],
      ),
      _Facts(rows: rows),
    ],
  );
}

/// One of the connections of E.D.N.A. and how it is.
class _Connection extends StatelessWidget {
  const _Connection({
    super.key,
    required this.icon,
    required this.title,
    required this.badge,
    this.rows = const [],
    this.footnote,
  });

  final IconData icon;
  final String title;
  final Widget badge;
  final List<(String, String)> rows;
  final String? footnote;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          // The badge below the title where both do not fit.
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: EdnaTheme.orange),
                  const SizedBox(width: 12),
                  Flexible(child: Text(title)),
                ],
              ),
              badge,
            ],
          ),
        ),
        _Facts(rows: rows, footnote: footnote),
      ],
    ),
  );
}

/// Labelled values, and what there is to say about them.
class _Facts extends StatelessWidget {
  const _Facts({this.rows = const [], this.footnote});

  final List<(String, String)> rows;
  final String? footnote;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      label,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(child: SelectableText(value)),
                ],
              ),
            ),
        ],
        if (footnote != null) ...[
          const SizedBox(height: 8),
          Text(
            footnote!,
            style: TextStyle(
              fontSize: EdnaTheme.fontSmall,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// A status in words with a coloured dot.
class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(final BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: ShapeDecoration(
      color: color.withValues(alpha: 0.15),
      shape: HudBorder(side: EdnaTheme.frameSide(color: color)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 10, color: color),
        const SizedBox(width: 8),
        Flexible(child: Text(text)),
      ],
    ),
  );
}

/// Words for the link a client has to its server.
String describeServerLink() {
  final issue = serverConnectionIssue.value;
  return switch (serverLinkState.value) {
    ServerLinkState.connected => tr('Connected'),
    ServerLinkState.connecting => tr('Connecting…'),
    ServerLinkState.failed => issue ?? tr('Connection failed'),
    null => tr('None selected'),
  };
}

/// The status of the EDSM travel log: this instance's when it reads the
/// journal, the server's on clients; `null` where nobody uploads.
EdsmUploadStatus? _edsmStatus() => EdsmJournalUpload.instance.isRunning
    ? EdsmJournalUpload.instance.status
    : serverEdsmUploadStatus.value;

String _edsmResultText(final EdsmUploadResult result) => switch (result) {
  EdsmUploadResult.none => tr('On'),
  EdsmUploadResult.ok => tr('Sending'),
  EdsmUploadResult.failed => tr('EDSM not reachable'),
  EdsmUploadResult.notYours => tr('Key not yours'),
};

/// The status of the EDDN upload: this instance's when it reads the journal,
/// the server's on clients; `null` where nobody uploads.
EddnUploadStatus? _eddnStatus() => EddnUpload.instance.isRunning
    ? EddnUpload.instance.status
    : serverEddnUploadStatus.value;

String _eddnResultText(final EddnUploadResult result) => switch (result) {
  EddnUploadResult.none => tr('On'),
  EddnUploadResult.ok => tr('Sending'),
  EddnUploadResult.failed => tr('EDDN not reachable'),
  EddnUploadResult.refused => tr('Refused a message'),
};

Color _eddnResultColor(final EddnUploadResult result) => switch (result) {
  EddnUploadResult.none || EddnUploadResult.ok => EdnaTheme.ok,
  EddnUploadResult.failed || EddnUploadResult.refused => EdnaTheme.warn,
};

Color _edsmResultColor(final EdsmUploadResult result) => switch (result) {
  EdsmUploadResult.none || EdsmUploadResult.ok => EdnaTheme.ok,
  EdsmUploadResult.failed => EdnaTheme.warn,
  EdsmUploadResult.notYours => EdnaTheme.danger,
};
