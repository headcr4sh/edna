import 'package:edna/exploration/survey_options.dart' show SurveySort;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/animated_order_column.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// The heading of an [OverlayList] or another text over the system map.
class OverlayHeading extends StatelessWidget {
  const OverlayHeading(this.title, {super.key, this.actions, this.trailing});

  final String title;
  final Widget? actions;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(bottom: 4, right: 4),
    // Separate the fixed heading from rows scrolling over the map.
    decoration: BoxDecoration(
      border: Border(bottom: EdnaTheme.frameSide(color: EdnaTheme.headingRule)),
    ),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FittedBox(fit: BoxFit.scaleDown, child: EdnaHeading(title)),
              if (actions case final buttons?)
                FittedBox(fit: BoxFit.scaleDown, child: buttons),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Keep the title and completion count visible as the targets scroll.
class OverlayList extends StatefulWidget {
  const OverlayList({
    required super.key,
    required this.title,
    this.count,
    this.trailing,
    this.sort,
    this.onSort,
    this.approximateRoute = false,
    required this.systemKey,
    required this.rows,
  });

  final String title;
  final int? count;

  /// Said beside the title instead of the number of [rows].
  final String? trailing;
  final SurveySort? sort;
  final ValueChanged<SurveySort>? onSort;
  final bool approximateRoute;
  final Key systemKey;
  final List<Widget> rows;

  @override
  State<OverlayList> createState() => _OverlayListState();
}

class _OverlayListState extends State<OverlayList> {
  final _horizontal = ScrollController();
  final _vertical = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    return IntrinsicWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 5, 6, 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OverlayHeading(
              widget.title,
              actions: widget.onSort == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: SurveySort.values.map(_sortButton).toList(),
                    ),
              trailing: Text(
                widget.trailing ??
                    (widget.count == null
                        ? formatNumber(rows.length)
                        : '${widget.count} / ${rows.length}'),
                style: EdnaTheme.numbers(
                  fontSize: EdnaTheme.fontBody,
                  color: widget.count == rows.length
                      ? EdnaTheme.ok
                      : EdnaTheme.orange,
                ),
              ),
            ),
            Flexible(child: _scrollArea(context, rows)),
          ],
        ),
      ),
    );
  }

  Widget _sortButton(SurveySort sort) {
    final (icon, tooltip) = switch (sort) {
      SurveySort.name => (Icons.sort_by_alpha, tr('Sort by name')),
      SurveySort.route => (
        Icons.route_outlined,
        widget.approximateRoute
            ? tr('Sort by flight route (approximate for large lists)')
            : tr('Sort by flight route'),
      ),
      SurveySort.value => (
        Icons.payments_outlined,
        tr('Sort by estimated value'),
      ),
    };
    return IconButton(
      tooltip: tooltip,
      isSelected: sort == widget.sort,
      icon: Icon(icon, color: EdnaTheme.orange),
      selectedIcon: Icon(icon, color: Colors.white),
      iconSize: 17,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 26, height: 24),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      onPressed: () {
        if (_vertical.hasClients) _vertical.jumpTo(0);
        widget.onSort!(sort);
      },
    );
  }

  // Both thumbs belong to the viewport. Scrolling down must not move the
  // horizontal thumb out of reach, or vice versa.
  Widget _scrollArea(BuildContext context, List<Widget> rows) =>
      ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _vertical,
          notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
          thickness: 4,
          child: Scrollbar(
            controller: _horizontal,
            notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
            thumbVisibility: true,
            thickness: 4,
            child: SingleChildScrollView(
              key: widget.systemKey,
              controller: _vertical,
              child: SingleChildScrollView(
                controller: _horizontal,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(right: 8, bottom: 5),
                child: IntrinsicWidth(
                  child: AnimatedOrderColumn(children: rows),
                ),
              ),
            ),
          ),
        ),
      );
}
