import 'package:edna/data/remote_data.dart' show DataFetcher, RemoteData;
import 'package:edna/l10n/dates.dart';
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/debug/cache_panel.dart';
import 'package:edna/debug/caches.dart';
import 'package:edna/debug/error_log.dart';
import 'package:edna/debug/log_store.dart';
import 'package:edna/debug/mdns_panel.dart';
import 'package:edna/debug/sql/database_panel.dart';
import 'package:edna/debug/sql/sql_access_stub.dart'
    if (dart.library.io) 'package:edna/debug/sql/sql_access_io.dart'
    show sqlAccess;
import 'package:edna/debug/sql/sql_model.dart' show SqlAccess;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/mdns_manager.dart' show MdnsManager;
import 'package:edna/settings/preference_widgets.dart'
    show PreferenceCategory, PreferenceConsole;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart' show HudBorder;
import 'package:edna/widgets/hud_search.dart';
import 'package:material_ui/material_ui.dart';

/// What helps to find out what went wrong: the logs and the errors of this
/// run, the servers on the network, the databases and the caches, in
/// subsections like the preferences.
class DebugView extends StatelessWidget {
  const DebugView({
    super.key,
    this.store,
    this.errors,
    this.mdns,
    this.ownId,
    this.sql,
    this.caches,
  });

  final LogStore? store;
  final ErrorLog? errors;
  final MdnsManager? mdns;

  /// The server id of this instance; for tests, else read from the trust.
  final String? ownId;

  /// The databases; those of this device by default.
  final SqlAccess? sql;

  /// The caches; those of this device by default.
  final List<AppCache>? caches;

  @override
  Widget build(final BuildContext context) => PreferenceConsole(
    keyPrefix: 'debug',
    categories: [
      PreferenceCategory(
        id: 'logs',
        icon: Icons.receipt_long_outlined,
        title: tr('Logs'),
        subtitle: tr('Messages & requests'),
        explanation: tr(
          'What E.D.N.A. says, and every request to the services it talks '
          'to with the answer. API keys and tokens are never shown. The log '
          'is kept for a while, but never takes more than 100 MB. A client '
          'talks to its server alone and shows the log of its server too.',
        ),
        body: () => LogsPanel(
          store: store ?? LogStore.instance,
          server: RemoteData.instance.remote,
          localStreams: ExternalAccess.allowed
              ? LogStream.values
              : const [LogStream.app],
        ),
      ),
      PreferenceCategory(
        id: 'errors',
        icon: Icons.error_outline,
        title: tr('Errors'),
        subtitle: tr('Since launch'),
        explanation: tr(
          'The errors since E.D.N.A. was started, the latest first. An error '
          'which happened more than once is listed once, with how often.',
        ),
        body: () => ErrorsPanel(errors: errors ?? ErrorLog.instance),
      ),
      PreferenceCategory(
        id: 'mdns',
        icon: Icons.wifi_tethering,
        title: tr('mDNS'),
        subtitle: tr('Servers on the network'),
        explanation: tr(
          'The E.D.N.A. servers found on the local network by mDNS, this '
          'one included, with what each announces about itself.',
        ),
        body: () => MdnsPanel(
          mdns: mdns ?? MdnsManager.instance,
          ownId: ownId ?? ownServerId(),
        ),
      ),
      if (sql ?? sqlAccess case final access?)
        PreferenceCategory(
          id: 'databases',
          icon: Icons.storage_outlined,
          title: tr('Databases'),
          subtitle: tr('Browse & query'),
          explanation: tr(
            'The SQLite databases E.D.N.A. keeps on this device, to look at '
            'and to query. They are opened for reading only: nothing can be '
            'changed here.',
          ),
          body: () => DatabasePanel(access: access),
        ),
      PreferenceCategory(
        id: 'caches',
        icon: Icons.cached,
        title: tr('Caches'),
        subtitle: tr('Size & clearing'),
        explanation: tr(
          'What E.D.N.A. fetched and keeps on this device, so that it need '
          'not ask again. Once cleared, it is fetched anew when it is next '
          'needed. Your own data stays: the galaxy, bookmarks, met '
          'commanders, settings and logins. A pause a service asked for '
          'lasts until it is over.',
        ),
        body: () => CachePanel(caches: caches ?? appCaches()),
      ),
    ],
  );
}

/// The newest entries of one log stream, with a search.
class LogsPanel extends StatefulWidget {
  const LogsPanel({
    super.key,
    required this.store,
    this.server,
    this.localStreams = LogStream.values,
  });

  final LogStore store;

  /// How a client asks its server, for the log of the server; `null` on an
  /// instance which follows no server.
  final DataFetcher? server;

  /// The streams of this instance shown: a client talks to nobody but its
  /// server and only has the log of the app.
  final List<LogStream> localStreams;

  /// The most entries shown.
  static const int limit = 500;

  @override
  State<LogsPanel> createState() => _LogsPanelState();
}

class _LogsPanelState extends State<LogsPanel> {
  final TextEditingController _search = TextEditingController();
  LogStream _stream = LogStream.app;

  /// Whether the log of the server is shown, see [LogsPanel.server].
  bool _fromServer = false;

  /// Why the log of the server could not be read.
  String? _serverError;

  List<LogStream> get _streams =>
      _fromServer ? LogStream.values : widget.localStreams;

  /// Oldest first; else, as by default, newest first.
  bool _ascending = false;
  List<LogEntry> _entries = const [];
  bool _loading = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    widget.store.removeListener(_reload);
    _search.dispose();
    super.dispose();
  }

  /// Reads the entries again; asked while reading, it reads once more after.
  Future<void> _reload() async {
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      do {
        _again = false;
        final server = widget.server;
        List<LogEntry> entries;
        String? error;
        if (_fromServer && server != null) {
          try {
            final answer = await server(DataKind.logs, {
              'stream': _stream.name,
              'search': _search.text.trim(),
              'limit': LogsPanel.limit,
              'ascending': _ascending,
            });
            entries = [
              if (answer is List)
                for (final e in answer) ?LogEntry.fromJson(e),
            ];
          } on Object catch (e) {
            entries = const [];
            error = '$e';
          }
        } else {
          entries = await widget.store.query(
            _stream,
            search: _search.text.trim(),
            limit: LogsPanel.limit,
            ascending: _ascending,
          );
        }
        if (!mounted) return;
        setState(() {
          _entries = entries;
          _serverError = error;
        });
      } while (_again);
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(final BuildContext context) {
    final search = HudSearchField(
      key: const ValueKey('log-search'),
      controller: _search,
      hintText: tr('Search the log'),
      onChanged: (_) => _reload(),
    );
    final choice = HudDropdown<LogStream>(
      key: const ValueKey('log-stream'),
      value: _stream,
      items: _streams,
      labelOf: (final s) => s.label,
      icon: Icons.filter_list,
      onChanged: (final s) {
        setState(() => _stream = s);
        _reload();
      },
    );
    final sort = HudToolButton(
      key: const ValueKey('log-sort'),
      icon: _ascending ? Icons.arrow_upward : Icons.arrow_downward,
      tooltip: _ascending
          ? tr('Oldest first - show the newest first')
          : tr('Newest first - show the oldest first'),
      onPressed: () {
        setState(() => _ascending = !_ascending);
        _reload();
      },
    );
    final server = widget.server;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (server != null)
          Padding(
            padding: HudSearch.padding,
            child: Row(
              spacing: HudSearch.gap,
              children: [
                Expanded(
                  child: HudDropdown<bool>(
                    key: const ValueKey('log-source'),
                    value: _fromServer,
                    items: const [false, true],
                    labelOf: (final s) =>
                        s ? tr('The E.D.N.A. server') : tr('This device'),
                    icon: _fromServer ? Icons.dns_outlined : Icons.devices,
                    onChanged: (final s) {
                      setState(() {
                        _fromServer = s;
                        if (!_streams.contains(_stream)) {
                          _stream = LogStream.app;
                        }
                      });
                      _reload();
                    },
                  ),
                ),
                // The log of the server is read when asked, not as it grows.
                if (_fromServer)
                  HudToolButton(
                    key: const ValueKey('log-refresh'),
                    icon: Icons.refresh,
                    tooltip: tr('Read the log of the server again'),
                    onPressed: _reload,
                  ),
              ],
            ),
          ),
        if (_fromServer)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: Text(
              _serverError == null
                  ? tr('The log of the E.D.N.A. server, as it sends it.')
                  : tr('The log of the server cannot be read: {error}', {
                      'error': _serverError,
                    }),
              key: const ValueKey('log-server-note'),
              style: TextStyle(
                fontSize: EdnaTheme.fontSmall,
                color: _serverError == null
                    ? EdnaTheme.label
                    : EdnaTheme.danger,
              ),
            ),
          ),
        Padding(
          padding: HudSearch.padding,
          child: LayoutBuilder(
            builder: (final context, final constraints) =>
                constraints.maxWidth < 480
                ? Column(
                    spacing: HudSearch.gap,
                    children: [
                      search,
                      Row(
                        spacing: HudSearch.gap,
                        children: [
                          Expanded(child: choice),
                          sort,
                        ],
                      ),
                    ],
                  )
                : Row(
                    spacing: HudSearch.gap,
                    children: [
                      Expanded(child: search),
                      SizedBox(width: 220, child: choice),
                      sort,
                    ],
                  ),
          ),
        ),
        if (_entries.length >= LogsPanel.limit)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            child: Text(
              tr('The newest {n} entries.', {'n': LogsPanel.limit}),
              key: const ValueKey('log-limit'),
              style: TextStyle(
                fontSize: EdnaTheme.fontSmall,
                color: EdnaTheme.label,
              ),
            ),
          ),
        Expanded(
          child: _entries.isEmpty
              ? _Empty(
                  _search.text.trim().isEmpty
                      ? tr('Nothing logged yet.')
                      : tr('No entry matches the search.'),
                )
              : ListView.builder(
                  key: const ValueKey('log-list'),
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemCount: _entries.length,
                  itemBuilder: (final context, final i) =>
                      _LogTile(entry: _entries[i]),
                ),
        ),
      ],
    );
  }
}

Color _levelColor(final LogLevel level) => switch (level) {
  LogLevel.error => EdnaTheme.danger,
  LogLevel.warning => EdnaTheme.warn,
  LogLevel.info => EdnaTheme.orange,
  LogLevel.debug => EdnaTheme.label,
};

/// When [t] was, to the millisecond, in the time the player chose (see
/// `timeDisplay`); with the date unless it is [today]'s.
String logTime(final DateTime t, {final DateTime? today}) =>
    sameDay(t, today ?? DateTime.now())
    ? formatClock(t, millis: true)
    : formatDateTime(t, millis: true);

/// [t] exactly, with its offset from UTC, e.g. for a tooltip.
String logTimeExact(final DateTime t) {
  if (timeDisplay == TimeDisplay.game) {
    return '${formatDateTime(t, millis: true)} UTC';
  }
  final local = t.toLocal();
  final offset = local.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  return '${local.toIso8601String()}'
      '$sign${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}

const TextStyle _mono = TextStyle(
  fontFamily: 'monospace',
  fontSize: EdnaTheme.fontSmall,
  height: 1.35,
  color: EdnaTheme.textHighEmphasis,
);

/// One entry; tapped, it shows its details.
class _LogTile extends StatefulWidget {
  const _LogTile({required this.entry});

  final LogEntry entry;

  @override
  State<_LogTile> createState() => _LogTileState();
}

class _LogTileState extends State<_LogTile> {
  bool _open = false;

  @override
  Widget build(final BuildContext context) {
    final e = widget.entry;
    final color = _levelColor(e.level);
    final detail = e.detail;
    final hasDetail = detail != null && detail.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: HudSearch.fill,
        border: Border(
          left: EdnaTheme.frameSide(color: color, width: EdnaTheme.stripe),
        ),
      ),
      child: InkWell(
        onTap: hasDetail ? () => setState(() => _open = !_open) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tooltip(
                    message: logTimeExact(e.at),
                    child: Text(
                      logTime(e.at),
                      key: const ValueKey('log-time'),
                      style: _mono.copyWith(color: EdnaTheme.label),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 64,
                    child: Text(
                      e.level.name.toUpperCase(),
                      softWrap: false,
                      style: _mono.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      e.message,
                      maxLines: _open ? null : 2,
                      overflow: _open ? null : TextOverflow.ellipsis,
                      style: _mono,
                    ),
                  ),
                  if (hasDetail)
                    Icon(
                      _open ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: EdnaTheme.label,
                    ),
                ],
              ),
              if (_open && hasDetail)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(8),
                  color: Colors.black.withValues(alpha: 0.35),
                  child: SelectableText(detail, style: _mono),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The errors of this run, each once.
class ErrorsPanel extends StatelessWidget {
  const ErrorsPanel({super.key, required this.errors});

  final ErrorLog errors;

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: errors,
    builder: (final context, _) {
      final records = errors.records;
      if (records.isEmpty) {
        return _Empty(tr('No errors since the start. o7'));
      }
      return ListView.builder(
        key: const ValueKey('error-list'),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        itemCount: records.length,
        itemBuilder: (final context, final i) => _ErrorTile(record: records[i]),
      );
    },
  );
}

class _ErrorTile extends StatefulWidget {
  const _ErrorTile({required this.record});

  final ErrorRecord record;

  @override
  State<_ErrorTile> createState() => _ErrorTileState();
}

class _ErrorTileState extends State<_ErrorTile> {
  bool _open = false;

  @override
  Widget build(final BuildContext context) {
    final r = widget.record;
    final danger = EdnaTheme.danger;
    final stack = r.stack;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: danger.withValues(alpha: 0.06),
        shape: HudBorder(side: EdnaTheme.frameSide(color: danger)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: stack == null ? null : () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.message,
                            maxLines: _open ? null : 3,
                            overflow: _open ? null : TextOverflow.ellipsis,
                            style: _mono,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            r.count == 1
                                ? tr('{source} · {time}', {
                                    'source': r.source,
                                    'time': logTime(r.last),
                                  })
                                : tr('{source} · first {first}, last {last}', {
                                    'source': r.source,
                                    'first': logTime(r.first),
                                    'last': logTime(r.last),
                                  }),
                            style: TextStyle(
                              fontSize: EdnaTheme.fontSmall,
                              color: EdnaTheme.label,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (r.count > 1) ...[
                      const SizedBox(width: 8),
                      _Counter(r.count),
                    ],
                  ],
                ),
                if (_open && stack != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(8),
                    color: Colors.black.withValues(alpha: 0.35),
                    child: SelectableText(stack, style: _mono),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How often an error happened.
class _Counter extends StatelessWidget {
  const _Counter(this.count);

  final int count;

  @override
  Widget build(final BuildContext context) => Container(
    key: const ValueKey('error-count'),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: ShapeDecoration(
      color: EdnaTheme.danger,
      shape: const HudBorder(),
    ),
    child: Text(
      '×$count',
      style: const TextStyle(
        fontFamily: EdnaTheme.fontFamily,
        color: Colors.black,
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(final BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: EdnaTheme.label),
      ),
    ),
  );
}
