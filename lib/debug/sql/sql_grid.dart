import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:edna/debug/sql/sql_editor.dart' show sqlTextStyle;
import 'package:edna/debug/sql/sql_model.dart';
import 'package:edna/l10n/numbers.dart' show formatNumber;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/hud_search.dart' show HudSearch;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// The rows of a [page] under its columns, scrolling both ways; a row opens
/// with all of its values.
class SqlGrid extends StatefulWidget {
  const SqlGrid({
    super.key,
    required this.page,
    this.orderBy,
    this.descending = false,
    this.onSort,
  });

  final SqlPage page;

  /// The column the rows are sorted by, if [onSort] is given.
  final String? orderBy;
  final bool descending;
  final ValueChanged<String>? onSort;

  @override
  State<SqlGrid> createState() => _SqlGridState();
}

class _SqlGridState extends State<SqlGrid> {
  final ScrollController _across = ScrollController();
  final ScrollController _down = ScrollController();

  static const double _rowHeight = 28;

  /// The width of a character, about, and of the space beside a value.
  static const double _character = 8;
  static const double _space = 20;

  late List<double> _widths = _measure();

  @override
  void didUpdateWidget(final SqlGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) {
      _widths = _measure();
      if (_down.hasClients) _down.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _across.dispose();
    _down.dispose();
    super.dispose();
  }

  List<double> _measure() => [
    for (final (i, name) in widget.page.columns.indexed)
      widget.page.rows
                  .fold(
                    // The arrow of the sorted column fits too.
                    name.length + 3,
                    (final most, final row) =>
                        math.max(most, sqlValueText(row[i]).length),
                  )
                  .clamp(5, 40) *
              _character +
          _space,
  ];

  @override
  Widget build(final BuildContext context) {
    final page = widget.page;
    final width = _widths.fold(0.0, (final sum, final w) => sum + w);
    Widget cell(final int column, final Widget child) => SizedBox(
      width: _widths[column],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(alignment: Alignment.centerLeft, child: child),
      ),
    );
    return LayoutBuilder(
      builder: (final context, final constraints) => Scrollbar(
        controller: _across,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _across,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: math.max(width, constraints.maxWidth),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  Container(
                    height: _rowHeight,
                    decoration: BoxDecoration(
                      color: HudSearch.fill,
                      border: Border(bottom: EdnaTheme.frameSide()),
                    ),
                    child: Row(
                      children: [
                        for (final (i, name) in page.columns.indexed)
                          InkWell(
                            key: ValueKey('sql-column-$name'),
                            onTap: widget.onSort == null
                                ? null
                                : () => widget.onSort!(name),
                            child: cell(i, _heading(name)),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: _down,
                      itemExtent: _rowHeight,
                      itemCount: page.rows.length,
                      itemBuilder: (final context, final r) => InkWell(
                        key: ValueKey('sql-row-$r'),
                        onTap: () => _open(page.rows[r]),
                        child: ColoredBox(
                          color: r.isOdd
                              ? EdnaTheme.orange.withValues(alpha: 0.05)
                              : Colors.transparent,
                          child: Row(
                            children: [
                              for (final (i, value) in page.rows[r].indexed)
                                cell(
                                  i,
                                  Text(
                                    sqlValueText(value),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _styleOf(value),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(final String name) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sqlTextStyle.copyWith(
            color: EdnaTheme.orange,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      if (widget.onSort != null && name == widget.orderBy)
        Icon(
          widget.descending ? Icons.arrow_downward : Icons.arrow_upward,
          size: 14,
          color: EdnaTheme.orange,
        ),
    ],
  );

  static TextStyle _styleOf(final Object? value) => switch (value) {
    null => sqlTextStyle.copyWith(
      color: EdnaTheme.textDisabled,
      fontStyle: FontStyle.italic,
    ),
    SqlCut(blob: true) => sqlTextStyle.copyWith(color: EdnaTheme.label),
    _ => sqlTextStyle,
  };

  void _open(final List<Object?> row) => unawaited(
    showDialog<void>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(tr('Row')),
        content: SizedBox(
          width: 640,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, value) in row.indexed)
                _Value(name: widget.page.columns[i], value: value),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Close')),
          ),
        ],
      ),
    ),
  );
}

/// A value on one line, short enough to be laid out.
String sqlValueText(final Object? value) {
  final text = switch (value) {
    null => 'NULL',
    SqlCut(blob: true, :final text) => "x'$text'",
    _ => '$value',
  };
  return (text.length > 200 ? '${text.substring(0, 200)}…' : text).replaceAll(
    RegExp(r'\s+'),
    ' ',
  );
}

/// A column of a row with all of its value, to be copied.
class _Value extends StatelessWidget {
  const _Value({required this.name, required this.value});

  final String name;
  final Object? value;

  @override
  Widget build(final BuildContext context) {
    final value = this.value;
    final text = switch (value) {
      SqlCut(:final text) => text,
      _ => '${value ?? 'NULL'}',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: EdnaTheme.subHeading)),
              IconButton(
                tooltip: tr('Copy'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy, size: 16),
                onPressed: () => Clipboard.setData(ClipboardData(text: text)),
              ),
            ],
          ),
          SelectableText(text, style: _SqlGridState._styleOf(value)),
          if (value is SqlCut)
            Text(
              value.blob
                  ? tr('The beginning of {n} bytes', {
                      'n': formatNumber(value.length),
                    })
                  : tr('The beginning of {n} characters', {
                      'n': formatNumber(value.length),
                    }),
              style: TextStyle(
                color: EdnaTheme.label,
                fontSize: EdnaTheme.fontSmall,
              ),
            ),
        ],
      ),
    );
  }
}
