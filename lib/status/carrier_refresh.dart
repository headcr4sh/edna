import 'dart:async' show Timer, unawaited;

import 'package:edna/data/remote_data.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The host reports its cooldown without contacting Frontier.
class CarrierRefresh extends StatefulWidget {
  const CarrierRefresh({super.key, this.lastRefresh, this.label});

  final DateTime? lastRefresh;
  final String? label;

  @override
  State<CarrierRefresh> createState() => _CarrierRefreshState();
}

class _CarrierRefreshState extends State<CarrierRefresh> {
  late final Timer _ticker;
  DateTime? _until;
  DateTime? _checkedAt;
  bool _available = false;
  bool _hostBusy = false;
  bool _refreshing = false;
  bool _checking = false;
  int _generation = 0;
  String? _result;

  int get _seconds {
    final ms = _until?.difference(DateTime.now()).inMilliseconds ?? 0;
    return ms > 0 ? (ms / 1000).ceil() : 0;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_check());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_until != null) {
        setState(() {
          if (_seconds == 0) _until = null;
        });
      }
      final checkedAt = _checkedAt;
      if (checkedAt == null ||
          DateTime.now().difference(checkedAt) >= const Duration(seconds: 5)) {
        unawaited(_check());
      }
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  void _update(Object? value) {
    final data = value is Map ? value : const {};
    _available = data['available'] == true;
    _hostBusy = data['busy'] == true;
    final remaining = data['remainingMs'];
    _until = remaining is int && remaining > 0
        ? DateTime.now().add(Duration(milliseconds: remaining))
        : null;
  }

  Future<void> _check() async {
    if (_checking || _refreshing) return;
    _checking = true;
    final generation = _generation;
    Object? result;
    try {
      result = await RemoteData.instance.get(
        DataKind.carrierRefreshStatus,
        const {},
      );
    } on Object {
      result = null;
    } finally {
      _checking = false;
    }
    if (mounted && generation == _generation) {
      setState(() {
        _checkedAt = DateTime.now();
        _update(result);
      });
    }
  }

  Future<void> _refresh() async {
    _generation++;
    setState(() {
      _refreshing = true;
      _result = null;
    });
    Object? response;
    try {
      response = await RemoteData.instance.get(
        DataKind.carrierRefresh,
        const {},
      );
    } on Object {
      response = null;
    }
    if (!mounted) return;
    setState(() {
      _refreshing = false;
      _checkedAt = DateTime.now();
      _update(response);
      _result = response is Map ? response['result'] as String? : 'unavailable';
    });
  }

  @override
  Widget build(BuildContext context) {
    final busy = _refreshing || _hostBusy;
    final seconds = _seconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('carrier-refresh'),
              onPressed: _available && !busy && seconds == 0 ? _refresh : null,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(widget.label ?? tr('Refresh carrier')),
            ),
            if (seconds > 0)
              Text(tr('{seconds}s remaining', {'seconds': '$seconds'})),
            if (widget.lastRefresh case final DateTime at)
              Text(tr('Last refresh {time}', {'time': formatDateTime(at)})),
          ],
        ),
        if (_result == 'unavailable' && seconds == 0)
          Text(
            tr('Carrier refresh failed.'),
            style: TextStyle(color: EdnaTheme.warn),
          ),
        if (_result == 'journalChanged')
          Text(
            tr('The carrier changed during the refresh. Try again.'),
            style: TextStyle(color: EdnaTheme.warn),
          ),
      ],
    );
  }
}
