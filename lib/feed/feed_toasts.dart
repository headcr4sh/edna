import 'dart:async';

import 'package:edna/app_settings.dart';
import 'package:edna/feed/feed_model.dart';
import 'package:edna/feed/feed_text.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show pageRequest;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

/// The colour of [severity]: the colours of the HUD of the game.
Color feedSeverityColor(final FeedSeverity severity) => switch (severity) {
  FeedSeverity.danger => EdnaTheme.danger,
  FeedSeverity.warning => EdnaTheme.warn,
  FeedSeverity.success => EdnaTheme.ok,
  FeedSeverity.info => EdnaTheme.orange,
};

/// Shows a toast over [child] for every new entry of the feed - unless this
/// device switched toasts of its category off, see
/// `EdnaAppSettings.feedNoToast`.
///
/// What was in the feed before (the replay of the journal, the feed a client
/// gets on connecting) is no news: only entries with an id above the highest
/// seen so far are, and only while they are fresh.
class FeedToasts extends StatefulWidget {
  const FeedToasts({
    super.key,
    required this.child,
    this.feed,
    this.now,
    this.noToast,
  });

  final Widget child;

  /// The feed to watch, [SessionStorage] by default (for tests).
  final ValueListenable<List<FeedEntry>>? feed;

  /// The clock, for tests.
  final DateTime Function()? now;

  /// The categories without toasts, the settings by default (for tests).
  final Set<String> Function()? noToast;

  /// How many toasts are shown at once.
  static const int maxShown = 3;

  /// How old an entry may be to still be news.
  static const Duration fresh = Duration(minutes: 2);

  @override
  State<FeedToasts> createState() => _FeedToastsState();
}

class _FeedToastsState extends State<FeedToasts> {
  late final ValueListenable<List<FeedEntry>> _feed =
      widget.feed ?? _SessionFeed();
  int? _lastSeen;
  final List<FeedEntry> _shown = [];
  final Map<int, Timer> _timers = {};

  @override
  void initState() {
    super.initState();
    _feed.addListener(_onFeed);
    _onFeed();
  }

  @override
  void dispose() {
    _feed.removeListener(_onFeed);
    if (_feed case final _SessionFeed own) own.dispose();
    for (final t in _timers.values) {
      t.cancel();
    }
    super.dispose();
  }

  void _onFeed() {
    final feed = _feed.value;
    final last = feed.isEmpty ? 0 : feed.last.id;
    final seen = _lastSeen;
    // The first look, a replay, or a server which started anew: no news.
    final replaying = widget.feed == null && SessionStorage().isLoading;
    if (seen == null || last < seen || replaying) {
      _lastSeen = last;
      return;
    }
    if (last == seen) return;
    _lastSeen = last;
    final now = (widget.now ?? DateTime.now)();
    final off = (widget.noToast ?? () => EdnaAppSettings().feedNoToast)();
    final news = [
      for (final e in feed)
        if (e.id > seen &&
            !off.contains(e.category.name) &&
            now.difference(e.at).abs() < FeedToasts.fresh)
          e,
    ];
    if (news.isEmpty) return;
    void show() {
      for (final e in news) {
        _shown.add(e);
        _timers[e.id] = Timer(
          e.severity == FeedSeverity.danger
              ? const Duration(seconds: 10)
              : const Duration(seconds: 6),
          () => _dismiss(e),
        );
      }
      while (_shown.length > FeedToasts.maxShown) {
        _timers.remove(_shown.removeAt(0).id)?.cancel();
      }
    }

    if (mounted) setState(show);
  }

  void _dismiss(final FeedEntry e) {
    _timers.remove(e.id)?.cancel();
    if (mounted) setState(() => _shown.remove(e));
  }

  @override
  Widget build(final BuildContext context) => Stack(
    children: [
      widget.child,
      Positioned(
        top: 8,
        right: 8,
        left: 8,
        child: Align(
          alignment: Alignment.topRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final e in _shown)
                  _Toast(
                    key: ValueKey('toast-${e.id}'),
                    entry: e,
                    onClose: () => _dismiss(e),
                    onOpen: () {
                      _dismiss(e);
                      pageRequest.value = e.kind == 'screenshot'
                          ? 'gallery'
                          : 'feed';
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _Toast extends StatelessWidget {
  const _Toast({
    super.key,
    required this.entry,
    required this.onClose,
    required this.onOpen,
  });

  final FeedEntry entry;
  final VoidCallback onClose;
  final VoidCallback onOpen;

  @override
  Widget build(final BuildContext context) {
    final color = feedSeverityColor(entry.severity);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: EdnaTheme.panelBg,
        elevation: 6,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: color),
          borderRadius: BorderRadius.circular(4),
        ),
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(feedCategoryIcon(entry.category), color: color, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(feedText(entry), style: TextStyle(color: color)),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('Close'),
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The feed of [SessionStorage] as a listenable of its own.
class _SessionFeed extends ChangeNotifier
    implements ValueListenable<List<FeedEntry>> {
  _SessionFeed() {
    SessionStorage().addListener(_changed);
  }

  int _last = -1;

  void _changed() {
    final feed = SessionStorage().feed;
    final last = feed.isEmpty ? 0 : feed.last.id;
    if (last == _last) return;
    _last = last;
    notifyListeners();
  }

  @override
  List<FeedEntry> get value => SessionStorage().feed;

  @override
  void dispose() {
    SessionStorage().removeListener(_changed);
    super.dispose();
  }
}
