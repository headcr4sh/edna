import 'package:edna/carrier/carrier_history.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/status/carrier_labels.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

class CarrierHistoryPage extends StatefulWidget {
  const CarrierHistoryPage({
    super.key,
    required this.market,
    required this.revision,
    this.onShowSystem,
  });

  final int market;
  final int revision;
  final void Function(String)? onShowSystem;

  @override
  State<CarrierHistoryPage> createState() => _CarrierHistoryPageState();
}

class _CarrierHistoryPageState extends State<CarrierHistoryPage> {
  DateTime? _start;
  DateTime? _end;
  CarrierHistoryKind? _kind;
  int _number = 1;
  int? _through;
  int _table = 0;
  late Future<Object?> _page;

  Future<Object?> _load() => RemoteData.instance.get(DataKind.carrierHistory, {
    'market': widget.market,
    'page': _number,
    'through': ?_through,
    'start': ?_start?.millisecondsSinceEpoch,
    if (_end case final DateTime end)
      'end': DateTime(end.year, end.month, end.day + 1).millisecondsSinceEpoch,
    'kind': ?_kind?.name,
  });

  @override
  void initState() {
    super.initState();
    _page = _load();
  }

  @override
  void didUpdateWidget(covariant CarrierHistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision && _number == 1) {
      _through = null;
      _page = _load();
    }
  }

  void _reload(VoidCallback change, {bool reset = false}) {
    setState(() {
      change();
      if (reset) {
        _number = 1;
        _through = null;
      }
      _table++;
      _page = _load();
    });
  }

  Future<void> _pick(bool start) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final first = start ? DateTime(2014) : _start ?? DateTime(2014);
    final last = start ? _end ?? today : today;
    final value = start ? _start : _end;
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: value ?? last,
      helpText: start ? tr('Start date') : tr('End date'),
    );
    if (!mounted || picked == null) return;
    _reload(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
    }, reset: true);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (start, value) in [(true, _start), (false, _end)])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _pick(start),
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(
                      value != null
                          ? formatDate(value)
                          : start
                          ? tr('Start date')
                          : tr('End date'),
                    ),
                  ),
                  if (value != null)
                    IconButton(
                      tooltip: tr('Clear'),
                      onPressed: () => _reload(() {
                        if (start) {
                          _start = null;
                        } else {
                          _end = null;
                        }
                      }, reset: true),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                ],
              ),
            DropdownButton<CarrierHistoryKind?>(
              value: _kind,
              onChanged: (kind) => _reload(() => _kind = kind, reset: true),
              items: [
                DropdownMenuItem(value: null, child: Text(tr('All events'))),
                for (final kind in CarrierHistoryKind.values)
                  DropdownMenuItem(value: kind, child: Text(_kindTitle(kind))),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        _columns(tr('Date'), tr('Event'), tr('Details'), header: true),
        const Divider(height: 1),
        Expanded(
          child: FutureBuilder<Object?>(
            future: _page,
            builder: (context, snapshot) {
              final waiting = snapshot.connectionState != ConnectionState.done;
              final data = snapshot.data;
              final current = data is Map && data['page'] is int
                  ? data['page'] as int
                  : 1;
              final total = data is Map && data['pages'] is int
                  ? data['pages'] as int
                  : 0;
              final through = data is Map && data['through'] is int
                  ? data['through'] as int
                  : null;
              final rows = <CarrierHistoryEvent>[
                if (data case {'events': final List<Object?> events})
                  for (final row in events)
                    ?CarrierHistoryEvent.tryFromJson(row),
              ];
              return Column(
                children: [
                  SizedBox(
                    height: 2,
                    child: waiting
                        ? const LinearProgressIndicator(minHeight: 2)
                        : null,
                  ),
                  Expanded(
                    child: rows.isEmpty
                        ? Center(
                            child: Text(
                              snapshot.hasError
                                  ? tr('Could not load carrier history.')
                                  : waiting
                                  ? ''
                                  : tr('No carrier events recorded.'),
                            ),
                          )
                        : ListView.separated(
                            key: ValueKey(_table),
                            primary: false,
                            itemCount: rows.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (_, index) {
                              final event = rows[index];
                              final row = _columns(
                                formatDateTime(event.at),
                                _eventTitle(event),
                                _details(event),
                              );
                              final system =
                                  event.kind == CarrierHistoryKind.jump
                                  ? event.subject
                                  : null;
                              return system == null ||
                                      widget.onShowSystem == null
                                  ? row
                                  : InkWell(
                                      onTap: () => widget.onShowSystem!(system),
                                      child: row,
                                    );
                            },
                          ),
                  ),
                  if (total > 0) _pagination(current, total, through, waiting),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _pagination(int current, int total, int? through, bool waiting) {
    final middle = (current - 2).clamp(3, total > 10 ? total - 7 : 3);
    final numbers = <int>[
      if (total <= 10)
        for (var i = 1; i <= total; i++) i
      else if (current <= 5 || current > total - 5) ...[
        for (var i = 1; i <= 5; i++) i,
        for (var i = total - 4; i <= total; i++) i,
      ] else ...[
        1,
        2,
        for (var i = middle; i < middle + 6; i++) i,
        total - 1,
        total,
      ],
    ];
    void goTo(int page) => _reload(() {
      _number = page;
      _through = through;
    });
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        IconButton(
          tooltip: tr('Previous page'),
          onPressed: waiting || current <= 1 ? null : () => goTo(current - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        for (final (index, number) in numbers.indexed) ...[
          if (index > 0 && number - numbers[index - 1] > 1) const Text('…'),
          Semantics(
            selected: current == number,
            child: TextButton(
              key: ValueKey('carrier-history-page-$number'),
              onPressed: waiting || current == number
                  ? null
                  : () => goTo(number),
              style: TextButton.styleFrom(
                minimumSize: const Size(32, 36),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                disabledForegroundColor: current == number
                    ? EdnaTheme.orange
                    : null,
                backgroundColor: current == number
                    ? EdnaTheme.orange.withValues(alpha: 0.16)
                    : null,
              ),
              child: Text(formatNumber(number)),
            ),
          ),
        ],
        IconButton(
          tooltip: tr('Next page'),
          onPressed: waiting || current >= total
              ? null
              : () => goTo(current + 1),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  Widget _columns(
    String date,
    String event,
    String details, {
    bool header = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    child: DefaultTextStyle.merge(
      style: header
          ? TextStyle(color: EdnaTheme.orange, fontWeight: FontWeight.bold)
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (text, flex) in [(date, 3), (event, 3), (details, 7)])
            Expanded(
              flex: flex,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(text),
              ),
            ),
        ],
      ),
    ),
  );

  String _kindTitle(CarrierHistoryKind kind) => switch (kind) {
    CarrierHistoryKind.purchase => tr('Carrier purchase'),
    CarrierHistoryKind.jump => tr('Jumps'),
    CarrierHistoryKind.service => tr('Services'),
    CarrierHistoryKind.finance => tr('Finance'),
    CarrierHistoryKind.settings => tr('Carrier settings'),
    CarrierHistoryKind.stock => tr('Service stock'),
    CarrierHistoryKind.decommission => tr('Decommissioning'),
  };

  String _eventTitle(CarrierHistoryEvent event) => switch ((
    event.kind,
    event.action,
  )) {
    (CarrierHistoryKind.jump, 'request') => tr('Jump requested'),
    (CarrierHistoryKind.jump, 'cancel') => tr('Jump cancelled'),
    (CarrierHistoryKind.jump, _) => tr('Jump completed'),
    (CarrierHistoryKind.service, 'activate') => tr('Service installed'),
    (CarrierHistoryKind.service, 'deactivate') => tr('Service removed'),
    (CarrierHistoryKind.service, 'pause') => tr('Service suspended'),
    (CarrierHistoryKind.service, 'resume') => tr('Service resumed'),
    (CarrierHistoryKind.service, 'replace') => tr('Crew replaced'),
    (CarrierHistoryKind.finance, 'deposit') => tr('Credits deposited'),
    (CarrierHistoryKind.finance, 'withdraw') => tr('Credits withdrawn'),
    (CarrierHistoryKind.settings, 'name') => tr('Carrier renamed'),
    (CarrierHistoryKind.settings, 'docking') => tr('Docking access changed'),
    (CarrierHistoryKind.settings, 'tariff') => tr('Service tariff'),
    (CarrierHistoryKind.stock, 'buypack') => tr('Stock purchased'),
    (CarrierHistoryKind.stock, 'sellpack') => tr('Stock sold'),
    (CarrierHistoryKind.stock, 'restockpack') => tr('Stock replenished'),
    (CarrierHistoryKind.decommission, 'request') => tr(
      'Decommissioning requested',
    ),
    (CarrierHistoryKind.decommission, 'cancel') => tr(
      'Decommissioning cancelled',
    ),
    _ => _kindTitle(event.kind),
  };

  String _details(CarrierHistoryEvent event) {
    final subject = event.subject;
    final kind = event.kind;
    if (event.action == 'tariff' && subject != null && event.amount != null) {
      final previous = event.detail == null ? '' : '${event.detail} % → ';
      return '${carrierServiceTitle(subject)} · $previous${event.amount} %';
    }
    return [
      if (subject != null)
        kind == CarrierHistoryKind.service
            ? carrierServiceTitle(subject)
            : subject,
      ?event.detail,
      if (event.amount case final int amount)
        switch (kind) {
          CarrierHistoryKind.purchase ||
          CarrierHistoryKind.finance => formatCredits(amount),
          _ => formatNumber(amount),
        },
    ].join(' · ');
  }
}
