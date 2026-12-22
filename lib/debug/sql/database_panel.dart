import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:edna/debug/sql/sql_editor.dart';
import 'package:edna/debug/sql/sql_grid.dart';
import 'package:edna/debug/sql/sql_history.dart';
import 'package:edna/debug/sql/sql_model.dart';
import 'package:edna/l10n/numbers.dart'
    show formatBytes, formatDecimal, formatNumber;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_loader.dart';
import 'package:edna/widgets/hud_search.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

/// The databases of this device: their tables page by page, filtered and
/// sorted, and queries of the player's own, which can be stopped.
class DatabasePanel extends StatefulWidget {
  const DatabasePanel({super.key, required this.access});

  final SqlAccess access;

  /// The rows of a page.
  static const int pageSize = 100;

  @override
  State<DatabasePanel> createState() => _DatabasePanelState();
}

class _DatabasePanelState extends State<DatabasePanel> {
  List<SqlDatabaseFile>? _files;
  SqlDatabaseFile? _file;

  /// Runs the statements.
  SqlConnection? _connection;

  /// Says what is wrong with a query while it is typed, also while another
  /// one runs.
  SqlConnection? _checker;
  List<SqlTable> _tables = const [];

  /// Whether queries are written, else tables browsed.
  bool _writing = false;

  SqlTable? _table;
  List<SqlFilter> _filters = const [];
  String? _orderBy;
  bool _descending = false;

  final SqlEditingController _query = SqlEditingController();
  Timer? _checkSoon;
  String _checked = '';

  /// What [_page] shows, for the pages after it.
  String? _sql;
  SqlPage? _page;
  int _offset = 0;

  /// Why there is no [_page].
  String? _problem;

  /// Runs while a statement does.
  Stopwatch? _running;
  bool _stopping = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _query.addListener(_onQuery);
    unawaited(_list());
  }

  @override
  void dispose() {
    _checkSoon?.cancel();
    _clock?.cancel();
    _query.dispose();
    unawaited(_connection?.close());
    unawaited(_checker?.close());
    super.dispose();
  }

  Future<void> _list() async {
    try {
      final files = await widget.access.databases();
      if (!mounted) return;
      setState(() => _files = files);
      if (files.isNotEmpty) await _open(files.first);
    } on Object catch (error) {
      if (mounted) setState(() => _problem = '$error');
    }
  }

  Future<void> _open(final SqlDatabaseFile file) async {
    unawaited(_connection?.close());
    unawaited(_checker?.close());
    setState(() {
      _file = file;
      _connection = _checker = null;
      _tables = const [];
      _table = null;
      _forget();
    });
    SqlConnection? connection;
    SqlConnection? checker;
    try {
      connection = await widget.access.open(file);
      checker = await widget.access.open(file);
      final tables = await connection.tables();
      // Meanwhile another one was chosen, or the page left.
      if (!mounted || _file != file) {
        unawaited(connection.close());
        unawaited(checker.close());
        return;
      }
      setState(() {
        _connection = connection;
        _checker = checker;
        _tables = tables;
      });
      _checked = '';
      _onQuery();
      if (!_writing && tables.isNotEmpty) _browse(tables.first);
    } on Object catch (error) {
      unawaited(connection?.close());
      unawaited(checker?.close());
      if (mounted && _file == file) setState(() => _problem = '$error');
    }
  }

  void _forget() {
    _sql = null;
    _page = null;
    _offset = 0;
    _problem = null;
  }

  void _browse(final SqlTable table) {
    setState(() {
      if (table != _table) {
        _table = table;
        _filters = const [];
        _orderBy = null;
        _descending = false;
      }
    });
    unawaited(_run(_browseSql!));
  }

  String? get _browseSql => _table == null
      ? null
      : browseSql(
          _table!,
          filters: _filters,
          orderBy: _orderBy,
          descending: _descending,
        );

  void _filter(final List<SqlFilter> filters) {
    setState(() => _filters = filters);
    unawaited(_run(_browseSql!));
  }

  void _sort(final String column) {
    if (_running != null) return;
    setState(() {
      _descending = _orderBy == column && !_descending;
      _orderBy = column;
    });
    unawaited(_run(_browseSql!));
  }

  void _runQuery() {
    final sql = _query.text.trim();
    final file = _file;
    if (sql.isEmpty || file == null || _running != null) return;
    SqlHistory.add(file.name, sql);
    unawaited(_run(_query.text));
  }

  Future<void> _run(final String sql, {final int offset = 0}) async {
    final connection = _connection;
    if (connection == null || _running != null) return;
    final watch = Stopwatch()..start();
    setState(() {
      _running = watch;
      _stopping = false;
      _problem = null;
    });
    _clock = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => setState(() {}),
    );
    SqlPage? page;
    String? problem;
    try {
      page = await connection.run(
        sql,
        offset: offset,
        limit: DatabasePanel.pageSize,
      );
    } on SqlIssue catch (issue) {
      problem = issue.kind == SqlIssueKind.cancelled
          ? tr('Cancelled after {n} s.', {'n': _seconds(watch.elapsed)})
          : _describe(issue);
      if (mounted && _writing && _query.text == sql) _query.issue = issue;
    }
    _clock?.cancel();
    if (!mounted) return;
    setState(() {
      _running = null;
      // Another database was chosen meanwhile: this is not about it.
      if (_connection != connection) return;
      _problem = problem;
      if (page != null) {
        _sql = sql;
        _page = page;
        _offset = offset;
      } else if (offset == 0) {
        _sql = null;
        _page = null;
        _offset = 0;
      }
    });
    if (_connection != connection && !_writing) {
      // The new one could not be read yet.
      if (_browseSql case final next?) unawaited(_run(next));
    }
  }

  void _stop() {
    _connection?.cancel();
    setState(() => _stopping = true);
  }

  /// Checks the query once the player stops typing.
  void _onQuery() {
    final sql = _query.text;
    if (sql == _checked) return;
    _checked = sql;
    _query.issue = null;
    _checkSoon?.cancel();
    if (sql.trim().isEmpty) return;
    _checkSoon = Timer(const Duration(milliseconds: 400), () async {
      final issue = await _checker?.check(sql);
      if (mounted && _query.text == sql) _query.issue = issue;
    });
  }

  static String _seconds(final Duration elapsed) =>
      (elapsed.inMilliseconds / 1000).toStringAsFixed(1);

  static String _describe(final SqlIssue issue) => switch (issue.kind) {
    SqlIssueKind.sqlite => issue.message,
    SqlIssueKind.notSelect => tr('Only SELECT statements can be run here.'),
    SqlIssueKind.several => tr('Only one statement at a time.'),
    SqlIssueKind.cancelled => '',
  };

  void _show({required final bool writing}) {
    if (_running != null || writing == _writing) return;
    setState(() {
      _writing = writing;
      _forget();
      // To go on from what was browsed.
      if (writing && _query.text.isEmpty) _query.text = _browseSql ?? '';
    });
    if (!writing) {
      final table = _table ?? _tables.firstOrNull;
      if (table != null) _browse(table);
    }
  }

  Future<void> _openHistory() async {
    final sql = await showDialog<String>(
      context: context,
      builder: (_) => _HistoryDialog(database: _file!.name),
    );
    if (sql != null && mounted) _query.text = sql;
  }

  @override
  Widget build(final BuildContext context) {
    final files = _files;
    final file = _file;
    if (files != null && files.isEmpty) {
      return Center(
        child: Text(
          tr('No databases on this device yet.'),
          style: TextStyle(color: EdnaTheme.label),
        ),
      );
    }
    if (files == null || file == null) {
      return _problem == null ? const SizedBox.shrink() : _message();
    }
    final idle = _running == null;
    return LayoutBuilder(
      builder: (final context, final constraints) {
        final narrow = constraints.maxWidth < 560;
        final database = HudDropdown<SqlDatabaseFile>(
          key: ValueKey('sql-database-${file.name}'),
          value: file,
          items: files,
          labelOf: (final f) => '${f.name} (${formatBytes(f.bytes)})',
          icon: Icons.storage_outlined,
          onChanged: (final f) {
            if (f != _file) unawaited(_open(f));
          },
        );
        final mode = SegmentedButton<bool>(
          key: const ValueKey('sql-mode'),
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            // As high as the dropdown beside it.
            minimumSize: const Size(0, HudSearch.height),
            maximumSize: const Size(double.infinity, HudSearch.height),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            backgroundColor: HudSearch.fill,
            foregroundColor: EdnaTheme.orange,
            selectedBackgroundColor: EdnaTheme.orange,
            selectedForegroundColor: Colors.black,
          ),
          segments: [
            ButtonSegment(value: false, label: Text(tr('Browse'))),
            const ButtonSegment(value: true, label: Text('SQL')),
          ],
          selected: {_writing},
          onSelectionChanged: idle
              ? (final chosen) => _show(writing: chosen.single)
              : null,
        );
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: HudSearch.padding,
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: HudSearch.gap,
                      children: [database, mode],
                    )
                  : Row(
                      spacing: HudSearch.gap,
                      children: [
                        Expanded(child: database),
                        mode,
                      ],
                    ),
            ),
            if (_writing) _editor() else _browser(),
            _status(),
            Expanded(
              child: _page == null
                  ? _problem == null
                        ? const SizedBox.shrink()
                        : _message()
                  : _page!.rows.isEmpty
                  ? Center(
                      child: Text(
                        tr('No rows.'),
                        style: TextStyle(color: EdnaTheme.label),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: SqlGrid(
                        page: _page!,
                        orderBy: _orderBy,
                        descending: _descending,
                        onSort: _writing ? null : _sort,
                      ),
                    ),
            ),
          ],
        );
        // On a low screen the page scrolls, so that the rows keep some room.
        const least = 460.0;
        return constraints.maxHeight >= least
            ? content
            : SingleChildScrollView(
                child: SizedBox(height: least, child: content),
              );
      },
    );
  }

  Widget _message() => Align(
    alignment: Alignment.topLeft,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      child: SelectableText(
        _problem!,
        key: const ValueKey('sql-problem'),
        style: TextStyle(color: EdnaTheme.danger),
      ),
    ),
  );

  Widget _browser() {
    final table = _table;
    if (table == null) return const SizedBox.shrink();
    final idle = _running == null;
    return Padding(
      padding: HudSearch.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: HudSearch.gap,
        children: [
          Row(
            spacing: HudSearch.gap,
            children: [
              Expanded(
                child: IgnorePointer(
                  ignoring: !idle,
                  child: HudDropdown<SqlTable>(
                    key: ValueKey('sql-table-${_file!.name}'),
                    value: table,
                    items: _tables,
                    labelOf: (final t) => t.name,
                    icon: Icons.table_rows_outlined,
                    onChanged: _browse,
                  ),
                ),
              ),
              HudToolButton(
                key: const ValueKey('sql-filter-add'),
                icon: Icons.filter_list,
                tooltip: tr('Add a filter'),
                onPressed: idle && table.columns.isNotEmpty ? _addFilter : null,
              ),
              HudToolButton(
                key: const ValueKey('sql-refresh'),
                icon: Icons.refresh,
                tooltip: tr('Read again'),
                onPressed: idle ? () => _browse(table) : null,
              ),
            ],
          ),
          if (_filters.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, f) in _filters.indexed)
                  InputChip(
                    key: ValueKey('sql-filter-$i'),
                    label: Text(
                      [
                        f.column.name,
                        _operatorLabel(f.operator),
                        if (f.operator.needsValue) f.value,
                      ].join(' '),
                    ),
                    onDeleted: idle
                        ? () => _filter([..._filters]..removeAt(i))
                        : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _addFilter() async {
    final filter = await showDialog<SqlFilter>(
      context: context,
      builder: (_) => _FilterDialog(columns: _table!.columns),
    );
    if (filter != null && mounted) _filter([..._filters, filter]);
  }

  Widget _editor() => Padding(
    padding: HudSearch.padding,
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            _runQuery,
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _runQuery,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          TextField(
            key: const ValueKey('sql-query'),
            controller: _query,
            minLines: 3,
            maxLines: 7,
            style: sqlTextStyle,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: 'SELECT ...',
              filled: true,
              fillColor: HudSearch.fill,
            ),
          ),
          ListenableBuilder(
            listenable: _query,
            builder: (_, _) {
              final issue = _query.issue;
              if (issue == null || issue.kind == SqlIssueKind.cancelled) {
                return const SizedBox.shrink();
              }
              return Text(
                _describe(issue),
                key: const ValueKey('sql-issue'),
                style: sqlTextStyle.copyWith(color: EdnaTheme.danger),
              );
            },
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('sql-run'),
                onPressed: _running == null && _connection != null
                    ? _runQuery
                    : null,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: Text(tr('Run (Ctrl+Enter)')),
              ),
              OutlinedButton.icon(
                key: const ValueKey('sql-history'),
                onPressed: _running == null ? _openHistory : null,
                icon: const Icon(Icons.history, size: 18),
                label: Text(tr('Query history')),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  /// How long it runs, with the button to stop it; then what came of it, with
  /// the buttons to the pages before and after.
  Widget _status() {
    final running = _running;
    final page = _page;
    final style = EdnaTheme.numbers(
      color: EdnaTheme.orange,
      fontSize: EdnaTheme.fontSmall,
    );
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          spacing: 10,
          children: running != null
              ? [
                  const EliteLoader(size: 28),
                  Expanded(
                    child: Text(
                      _stopping
                          ? tr('Stopping ... {n} s', {
                              'n': _seconds(running.elapsed),
                            })
                          : tr('Running for {n} s', {
                              'n': _seconds(running.elapsed),
                            }),
                      key: const ValueKey('sql-elapsed'),
                      style: style,
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('sql-cancel'),
                    onPressed: _stopping ? null : _stop,
                    icon: const Icon(Icons.stop, size: 18),
                    label: Text(tr('Cancel')),
                  ),
                ]
              : page == null
              ? const []
              : [
                  Expanded(
                    child: Text(
                      page.rows.isEmpty
                          ? tr('{n} s', {'n': _took(page.elapsed)})
                          : tr('Rows {from} to {to} in {n} s', {
                              'from': formatNumber(_offset + 1),
                              'to': formatNumber(_offset + page.rows.length),
                              'n': _took(page.elapsed),
                            }),
                      key: const ValueKey('sql-rows'),
                      style: style,
                    ),
                  ),
                  if (_offset > 0 || page.hasMore) ...[
                    HudToolButton(
                      key: const ValueKey('sql-previous'),
                      icon: Icons.chevron_left,
                      tooltip: tr('Previous page'),
                      onPressed: _offset == 0
                          ? null
                          : () => _run(
                              _sql!,
                              offset: math.max(
                                0,
                                _offset - DatabasePanel.pageSize,
                              ),
                            ),
                    ),
                    HudToolButton(
                      key: const ValueKey('sql-next'),
                      icon: Icons.chevron_right,
                      tooltip: tr('Next page'),
                      onPressed: page.hasMore
                          ? () => _run(
                              _sql!,
                              offset: _offset + DatabasePanel.pageSize,
                            )
                          : null,
                    ),
                  ],
                ],
        ),
      ),
    );
  }

  static String _took(final Duration elapsed) =>
      formatDecimal(elapsed.inMicroseconds / 1e6, digits: 3);
}

String _operatorLabel(final SqlOperator operator) => switch (operator) {
  SqlOperator.contains => tr('contains'),
  SqlOperator.equals => '=',
  SqlOperator.differs => '≠',
  SqlOperator.less => '<',
  SqlOperator.greater => '>',
  SqlOperator.isNull => tr('is empty (NULL)'),
  SqlOperator.notNull => tr('is not empty'),
};

/// Asks for a [SqlFilter] of one of the [columns].
class _FilterDialog extends StatefulWidget {
  const _FilterDialog({required this.columns});

  final List<SqlColumn> columns;

  @override
  State<_FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<_FilterDialog> {
  late SqlColumn _column = widget.columns.first;
  SqlOperator _operator = SqlOperator.contains;
  final TextEditingController _value = TextEditingController();

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _done() =>
      Navigator.of(context).pop(SqlFilter(_column, _operator, _value.text));

  @override
  Widget build(final BuildContext context) => AlertDialog(
    title: Text(tr('Add a filter')),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          HudDropdown<SqlColumn>(
            key: const ValueKey('sql-filter-column'),
            value: _column,
            items: widget.columns,
            labelOf: (final c) => c.name,
            onChanged: (final c) => setState(() => _column = c),
          ),
          HudDropdown<SqlOperator>(
            key: const ValueKey('sql-filter-operator'),
            value: _operator,
            items: SqlOperator.values,
            labelOf: _operatorLabel,
            onChanged: (final o) => setState(() => _operator = o),
          ),
          if (_operator.needsValue)
            TextField(
              key: const ValueKey('sql-filter-value'),
              controller: _value,
              autofocus: true,
              style: sqlTextStyle,
              decoration: InputDecoration(labelText: tr('Value')),
              onSubmitted: (_) => _done(),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(tr('Cancel')),
      ),
      FilledButton(
        key: const ValueKey('sql-filter-apply'),
        onPressed: _done,
        child: Text(tr('Apply')),
      ),
    ],
  );
}

/// The queries run before in [database], to be taken up again.
class _HistoryDialog extends StatefulWidget {
  const _HistoryDialog({required this.database});

  final String database;

  @override
  State<_HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends State<_HistoryDialog> {
  @override
  Widget build(final BuildContext context) {
    final queries = SqlHistory.of(widget.database);
    return AlertDialog(
      title: Text('${tr('Query history')}: ${widget.database}'),
      content: SizedBox(
        width: 560,
        child: queries.isEmpty
            ? Text(tr('No query run yet.'))
            : ListView.builder(
                shrinkWrap: true,
                itemCount: queries.length,
                itemBuilder: (final context, final i) => ListTile(
                  key: ValueKey('sql-history-$i'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    queries[i],
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: sqlTextStyle,
                  ),
                  onTap: () => Navigator.of(context).pop(queries[i]),
                ),
              ),
      ),
      actions: [
        if (queries.isNotEmpty)
          TextButton(
            key: const ValueKey('sql-history-clear'),
            onPressed: () => setState(() => SqlHistory.clear(widget.database)),
            child: Text(tr('Clear history')),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('Close')),
        ),
      ],
    );
  }
}
