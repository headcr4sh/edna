import 'package:edna/data/remote_data.dart';
import 'package:edna/earnings/earnings_tracker.dart';
import 'package:edna/earnings/earnings_view.dart' show EarningPayment;
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// The sessions of the commander [fid] before the one which began at
/// [before]; nothing if there are none. A panel of the pilot dossier.
class SessionHistoryView extends StatefulWidget {
  const SessionHistoryView({
    super.key,
    required this.fid,
    this.before,
    required this.modeOf,
  });

  final String? fid;
  final DateTime? before;

  /// How the game mode is called, given the private group.
  final String? Function(String? mode, String? group) modeOf;

  @override
  State<SessionHistoryView> createState() => _SessionHistoryViewState();
}

typedef _Session = ({
  EarningsState earnings,
  String? mode,
  int? credits,
  int? nextCredits,
  bool interrupted,
});

class _SessionHistoryViewState extends State<SessionHistoryView> {
  List<_Session> _sessions = const [];
  bool _more = false;
  bool _loading = false;

  /// The answers which still count: another commander makes the others old.
  int _asked = 0;

  /// The sessions whose payments are shown, `null` while they are loaded.
  final Map<DateTime, List<EarningEntry>?> _open = {};

  @override
  void initState() {
    super.initState();
    _load(widget.before);
  }

  @override
  void didUpdateWidget(final SessionHistoryView old) {
    super.didUpdateWidget(old);
    if (widget.fid == old.fid && widget.before == old.before) return;
    if (widget.fid != old.fid) _sessions = const [];
    _open.clear();
    _load(widget.before);
  }

  Future<void> _load(final DateTime? before, {final bool add = false}) async {
    final asked = ++_asked;
    if (widget.fid == null) return;
    _loading = true;
    Object? answer;
    try {
      answer = await RemoteData.instance.get(DataKind.sessionHistory, {
        'before': ?before?.millisecondsSinceEpoch,
      });
    } on Object {
      // An older server does not know the question: nothing to show.
    }
    if (!mounted || asked != _asked) return;
    final sessions = <_Session>[
      if (answer case {'sessions': final List<Object?> rows})
        for (final row in rows)
          if (row is Map && DateTime.tryParse('${row['started']}') != null)
            (
              earnings: EarningsState.tryFromJson(row),
              mode: widget.modeOf(
                row['mode'] as String?,
                row['group'] as String?,
              ),
              credits: (row['credits'] as num?)?.toInt(),
              nextCredits: (row['nextCredits'] as num?)?.toInt(),
              interrupted: row['interrupted'] == true,
            ),
    ];
    setState(() {
      _loading = false;
      _more = answer is Map && answer['more'] == true;
      _sessions = [if (add) ..._sessions, ...sessions];
    });
  }

  Future<void> _toggle(final DateTime started) async {
    if (_open.containsKey(started)) {
      setState(() => _open.remove(started));
      return;
    }
    setState(() => _open[started] = null);
    Object? answer;
    try {
      answer = await RemoteData.instance.get(DataKind.sessionHistory, {
        'session': started.millisecondsSinceEpoch,
      });
    } on Object {
      // Shown without its payments.
    }
    if (!mounted || !_open.containsKey(started)) return;
    setState(() => _open[started] = EarningsState.tryFromJson(answer).recent);
  }

  @override
  Widget build(final BuildContext context) {
    if (_sessions.isEmpty) return const SizedBox.shrink();
    return EdnaPanel(
      key: const ValueKey('earnings-history'),
      title: tr('Earlier sessions'),
      collapsible: true,
      children: [
        for (final session in _sessions) ..._session(context, session),
        if (_more)
          TextButton(
            key: const ValueKey('earnings-history-more'),
            onPressed: _loading
                ? null
                : () => setState(() {
                    _load(_sessions.last.earnings.started, add: true);
                  }),
            child: Text(tr('Show more')),
          ),
      ],
    );
  }

  Iterable<Widget> _session(
    final BuildContext context,
    final _Session session,
  ) sync* {
    final e = session.earnings;
    final started = e.started!;
    final open = _open.containsKey(started);
    final payments = _open[started];
    final small = Theme.of(context).textTheme.bodySmall;
    yield InkWell(
      key: ValueKey('session-${started.millisecondsSinceEpoch}'),
      onTap: () => _toggle(started),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(formatDateTime(started)),
                  Text(
                    [
                      if (e.span case final span?) formatDuration(span),
                      ?session.mode,
                      if (session.interrupted) tr('interrupted'),
                    ].join('  ·  '),
                    style: small,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${e.net > 0 ? '+' : ''}${formatCredits(e.net)}',
              style: EdnaTheme.numbers(
                color: e.isEmpty
                    ? EdnaTheme.label
                    : e.net < 0
                    ? EdnaTheme.danger
                    : EdnaTheme.ok,
              ),
            ),
            Icon(
              open ? Icons.expand_less : Icons.expand_more,
              color: EdnaTheme.orange,
            ),
          ],
        ),
      ),
    );
    if (!open) return;
    yield Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (session.credits case final credits?)
            Text(
              tr('Balance at the start: {credits}', {
                'credits': formatCredits(credits),
              }),
              style: small,
            ),
          if (session.nextCredits case final credits?)
            Text(
              tr('Balance at the next login: {credits}', {
                'credits': formatCredits(credits),
              }),
              style: small,
            ),
          if (session.interrupted)
            Text(
              tr('The game wrote no end of this session to its journal.'),
              style: small,
            ),
          if (!e.isEmpty)
            Text(
              tr('Earned {income} · spent {costs}', {
                'income': formatCredits(e.income),
                'costs': formatCredits(e.costs),
              }),
              style: small,
            ),
          if (payments != null)
            if (payments.isEmpty)
              Text(tr('No payments.'), style: small)
            else
              for (final payment in payments) EarningPayment(payment),
        ],
      ),
    );
  }
}
