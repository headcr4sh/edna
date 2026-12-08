import 'dart:async' show StreamSubscription, Timer;
import 'dart:convert' show JsonEncoder;
import 'package:edna/l10n/tr.dart';
import 'package:flutter/material.dart';
import 'package:edna/theme/edna_theme.dart';
import 'player_journal.dart'
    show PlayerJournalEventRecord, PlayerJournalEventRecordSource;

class PlayerJournalEventRecordLogWidget extends StatefulWidget {
  /// Event source to be used for displaying events.
  final PlayerJournalEventRecordSource _eventSource;

  const PlayerJournalEventRecordLogWidget({
    super.key,
    required PlayerJournalEventRecordSource eventSource,
  }) : _eventSource = eventSource;

  @override
  State<PlayerJournalEventRecordLogWidget> createState() =>
      _PlayerJournalEventRecordLogWidgetState();
}

class _PlayerJournalEventRecordLogWidgetState
    extends State<PlayerJournalEventRecordLogWidget> {
  final List<PlayerJournalEventRecord> _events = [];
  final Map<String, int> _eventTypeCounts = {};
  late final StreamSubscription<PlayerJournalEventRecord> _subscription;
  Timer? _relativeTimer;

  DateTime? _lastMessageTime;
  String _filterQuery = '';
  String? _selectedEventType;
  int _maxEvents = 1024;

  @override
  void initState() {
    super.initState();
    // Refresh relative "time ago" string every second
    _relativeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _lastMessageTime != null) {
        setState(() {});
      }
    });

    _subscription = widget._eventSource.stream().listen(
      (record) {
        if (!mounted) return;
        setState(() {
          _lastMessageTime = DateTime.now();
          _events.add(record);
          _eventTypeCounts[record.event] =
              (_eventTypeCounts[record.event] ?? 0) + 1;

          if (_events.length > _maxEvents) {
            int overflow = _events.length - _maxEvents;
            _events.removeRange(0, overflow);
          }
        });
      },
      onError: (error) {
        debugPrint('Error in PlayerJournal log stream: $error');
      },
    );
  }

  @override
  void dispose() {
    _relativeTimer?.cancel();
    _subscription.cancel();
    super.dispose();
  }

  String _formatTimeAgo(DateTime? time) {
    if (time == null) return tr('Never');
    final diff = DateTime.now().difference(time);
    if (diff.inSeconds < 5) return tr('Just now');
    if (diff.inSeconds < 60) return tr('{s}s ago', {'s': diff.inSeconds});
    if (diff.inMinutes < 60)
      return tr('{m}m {s}s ago', {
        'm': diff.inMinutes,
        's': diff.inSeconds % 60,
      });
    return tr('{h}h {m}m ago', {'h': diff.inHours, 'm': diff.inMinutes % 60});
  }

  List<PlayerJournalEventRecord> _getFilteredEvents() {
    return _events.where((record) {
      if (_selectedEventType != null && record.event != _selectedEventType) {
        return false;
      }
      if (_filterQuery.trim().isNotEmpty) {
        final query = _filterQuery.toLowerCase();
        final eventMatch = record.event.toLowerCase().contains(query);
        final rawJsonMatch = record.rawJson.toString().toLowerCase().contains(
          query,
        );
        final timeMatch = record.timestamp.toString().contains(query);
        return eventMatch || rawJsonMatch || timeMatch;
      }
      return true;
    }).toList();
  }

  Widget _buildTechnicalHUDHeader() {
    final activeFile =
        widget._eventSource.activeFile ??
        tr('Tailing Live File Stream / Memory');
    final lastTimeStr = _formatTimeAgo(_lastMessageTime);
    final totalCount = _events.length;
    final eventTypesCount = _eventTypeCounts.keys.length;

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: EdnaTheme.panelBorder, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.4),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.terminal, color: EdnaTheme.orange, size: 20),
              const SizedBox(width: 8),
              Text(
                tr('DIAGNOSTIC EVENT STREAM MONITOR'),
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _lastMessageTime == null
                      ? EdnaTheme.danger
                      : EdnaTheme.ok,
                  boxShadow: [
                    BoxShadow(
                      color: _lastMessageTime == null
                          ? EdnaTheme.danger
                          : EdnaTheme.ok,
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _lastMessageTime == null ? tr('IDLE') : tr('LIVE'),
                style: TextStyle(
                  color: _lastMessageTime == null
                      ? EdnaTheme.danger
                      : EdnaTheme.ok,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
            ],
          ),
          Divider(color: EdnaTheme.panelBorder, height: 16),
          // Technical Info Grid
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              _buildInfoItem(
                tr('TAILED FILE'),
                activeFile,
                Icons.insert_drive_file,
              ),
              _buildInfoItem(tr('LAST RECVD'), lastTimeStr, Icons.access_time),
              _buildInfoItem(
                tr('TOTAL EVENTS'),
                '$totalCount / $_maxEvents',
                Icons.receipt_long,
              ),
              _buildInfoItem(
                tr('EVENT TYPES'),
                tr('{count} Registered', {'count': eventTypesCount}),
                Icons.category,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value, IconData icon) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: EdnaTheme.darkOrange, size: 14),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 9,
                letterSpacing: 1.0,
                fontWeight: FontWeight.bold,
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterBar() {
    final types = _eventTypeCounts.keys.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              onChanged: (val) => setState(() => _filterQuery = val),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: tr('Search raw payload or event type...'),
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                prefixIcon: Icon(
                  Icons.search,
                  color: EdnaTheme.orange,
                  size: 18,
                ),
                filled: true,
                fillColor: EdnaTheme.panelBg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: EdnaTheme.panelBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: EdnaTheme.orange),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: EdnaTheme.panelBg,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: EdnaTheme.panelBorder),
            ),
            child: DropdownButton<String?>(
              value: _selectedEventType,
              dropdownColor: EdnaTheme.panelBg,
              underline: const SizedBox(),
              icon: Icon(Icons.filter_list, color: EdnaTheme.orange, size: 18),
              style: TextStyle(color: EdnaTheme.orange, fontSize: 12),
              hint: Text(
                tr('All Events'),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    tr('All Types'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
                ...types.map(
                  (t) => DropdownMenuItem<String?>(
                    value: t,
                    child: Text(
                      '$t (${_eventTypeCounts[t]})',
                      style: TextStyle(color: EdnaTheme.orange),
                    ),
                  ),
                ),
              ],
              onChanged: (val) => setState(() => _selectedEventType = val),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(final BuildContext context) {
    final filteredEvents = _getFilteredEvents();

    return Container(
      color: EdnaTheme.bgBlack,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          _buildTechnicalHUDHeader(),
          _buildFilterBar(),
          Expanded(
            child: filteredEvents.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.wifi_tethering,
                          color: EdnaTheme.darkOrange,
                          size: 40,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _events.isEmpty
                              ? tr('WAITING FOR EVENT STREAM DISPATCH...')
                              : tr('NO EVENTS MATCH FILTER'),
                          style: TextStyle(
                            color: EdnaTheme.orange,
                            fontSize: 13,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: filteredEvents.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      // Reverse order: newest at the top
                      final record =
                          filteredEvents[filteredEvents.length - 1 - index];
                      final prettyJson = const JsonEncoder.withIndent(
                        '  ',
                      ).convert(record.rawJson);

                      return Container(
                        decoration: BoxDecoration(
                          color: EdnaTheme.panelBg,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: EdnaTheme.panelBorder),
                        ),
                        child: Theme(
                          data: Theme.of(
                            context,
                          ).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 0,
                            ),
                            leading: Icon(
                              Icons.code,
                              color: EdnaTheme.orange,
                              size: 18,
                            ),
                            title: Row(
                              children: [
                                Text(
                                  record.event.toUpperCase(),
                                  style: TextStyle(
                                    color: EdnaTheme.orange,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  record.timestamp.toIso8601String().substring(
                                    11,
                                    19,
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ],
                            ),
                            children: [
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  border: Border(
                                    top: BorderSide(
                                      color: EdnaTheme.panelBorder,
                                    ),
                                  ),
                                ),
                                child: SelectableText(
                                  prettyJson,
                                  style: const TextStyle(
                                    color: Colors.amberAccent,
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
