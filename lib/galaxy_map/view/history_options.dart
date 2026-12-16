import 'package:edna/galaxy_map/flight_history.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

class FlightHistoryOptions extends StatelessWidget {
  const FlightHistoryOptions({
    super.key,
    required this.filter,
    required this.now,
    required this.onChanged,
  });

  final FlightHistoryFilter filter;
  final DateTime Function() now;
  final ValueChanged<FlightHistoryFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final zone = timeDisplay == TimeDisplay.game
        ? tr('Game time')
        : tr('Local time');
    Widget choice(
      String label,
      bool active,
      VoidCallback select, {
      IconData? icon,
    }) => ChoiceChip(
      label: Text(label),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      avatar: icon == null ? null : Icon(icon, size: 16),
      selected: active,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (selected) {
        if (selected || icon != null) select();
      },
    );

    Widget exact({required bool start}) {
      final at = start ? filter.from : filter.to;
      return choice(
        at == null ? tr('Date and time') : formatDateTime(at, seconds: true),
        at != null,
        () async {
          final current = now();
          final range = filter.range(current);
          final picked = await showDialog<DateTime>(
            context: context,
            builder: (context) => _VisitTimePicker(
              title: '${start ? tr('From') : tr('To')} · $zone',
              initial: start ? range.from : range.to,
              earliest: start ? null : filter.from,
              latest: start ? range.to : current,
            ),
          );
          if (picked == null || !context.mounted) return;
          onChanged(
            FlightHistoryFilter(
              period: filter.period,
              from: start ? picked : filter.from,
              to: start ? filter.to : picked,
            ),
          );
        },
        icon: Icons.calendar_month_outlined,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: EdnaHeading(tr('From'), level: HeadingLevel.sub)),
            Text(zone, style: theme.bodySmall),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final period in FlightPeriod.values)
              choice(
                switch (period) {
                  FlightPeriod.day => tr('Day (24 h)'),
                  FlightPeriod.week => tr('Week (7 d)'),
                  FlightPeriod.month => tr('Month (31 d)'),
                  FlightPeriod.year => tr('Year (365 d)'),
                },
                filter.from == null && filter.period == period,
                () => onChanged(
                  FlightHistoryFilter(period: period, to: filter.to),
                ),
              ),
            exact(start: true),
          ],
        ),
        EdnaTheme.blockGap,
        EdnaHeading(tr('To'), level: HeadingLevel.sub),
        Wrap(
          spacing: 6,
          children: [
            choice(
              tr('Now'),
              filter.to == null,
              () => onChanged(
                FlightHistoryFilter(period: filter.period, from: filter.from),
              ),
            ),
            exact(start: false),
          ],
        ),
      ],
    );
  }
}

/// Keep the real calendar for leap days, but label years like the game's clock.
class _GameCalendar extends GregorianCalendarDelegate {
  const _GameCalendar();

  @override
  DateTime now() => DateTime.now().toUtc();

  @override
  String formatYear(int year, MaterialLocalizations localizations) =>
      super.formatYear(year + gameYearOffset, localizations);

  @override
  String formatMonthYear(DateTime date, MaterialLocalizations localizations) =>
      super.formatMonthYear(
        DateTime(date.year + gameYearOffset, date.month),
        localizations,
      );
}

class _VisitTimePicker extends StatefulWidget {
  const _VisitTimePicker({
    required this.title,
    required this.initial,
    required this.earliest,
    required this.latest,
  });

  final String title;
  final DateTime initial;
  final DateTime? earliest;
  final DateTime latest;

  @override
  State<_VisitTimePicker> createState() => _VisitTimePickerState();
}

class _VisitTimePickerState extends State<_VisitTimePicker> {
  final _game = timeDisplay == TimeDisplay.game;
  DateTime _display(DateTime at) => _game ? at.toUtc() : at.toLocal();
  late DateTime _day = _display(widget.initial);
  late final _time = TextEditingController(
    text: formatClock(widget.initial, seconds: true),
  );
  String? _error;

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  RegExpMatch? get _parts => RegExp(
    r'^([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?$',
  ).firstMatch(_time.text.trim());

  Future<void> _pickTime() async {
    final parts = _parts;
    final picked = await showTimePicker(
      context: context,
      initialTime: parts == null
          ? TimeOfDay.fromDateTime(_display(widget.initial))
          : TimeOfDay(hour: int.parse(parts[1]!), minute: int.parse(parts[2]!)),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _error = null;
      final hour = picked.hour.toString().padLeft(2, '0');
      final minute = picked.minute.toString().padLeft(2, '0');
      _time.text = '$hour:$minute:00';
    });
  }

  void _confirm() {
    final match = _parts;
    if (match == null) {
      setState(() => _error = tr('Enter a time in HH:mm:ss format.'));
      return;
    }
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    final second = int.parse(match[3] ?? '0');
    final at = (_game ? DateTime.utc : DateTime.new)(
      _day.year,
      _day.month,
      _day.day,
      hour,
      minute,
      second,
    );
    if (at.hour != hour ||
        at.isAfter(widget.latest) ||
        (widget.earliest != null && at.isBefore(widget.earliest!))) {
      setState(() => _error = tr('Choose a time within the date range.'));
      return;
    }
    Navigator.pop(context, at.toUtc());
  }

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(12),
      title: Text(widget.title),
      content: SizedBox(
        width: 332,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CalendarDatePicker(
              initialDate: _day,
              firstDate: widget.earliest == null
                  ? DateTime(1970)
                  : _display(widget.earliest!),
              lastDate: _display(widget.latest),
              calendarDelegate: _game
                  ? const _GameCalendar()
                  : const GregorianCalendarDelegate(),
              onDateChanged: (day) => setState(() {
                _day = day;
                _error = null;
              }),
            ),
            TextFormField(
              controller: _time,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                prefixIcon: IconButton(
                  tooltip: material.timePickerDialHelpText,
                  icon: const Icon(Icons.schedule),
                  onPressed: _pickTime,
                ),
                labelText: formatDate(
                  _game ? DateTime.utc(_day.year, _day.month, _day.day) : _day,
                ),
                errorText: _error,
                errorMaxLines: 2,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onFieldSubmitted: (_) => _confirm(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(onPressed: _confirm, child: Text(material.okButtonLabel)),
      ],
    );
  }
}
