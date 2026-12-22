import 'dart:async' show unawaited;

import 'package:edna/debug/caches.dart';
import 'package:edna/l10n/numbers.dart' show formatBytes, formatNumber;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/response_cache.dart' show CacheUsage;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart' show HudBorder;
import 'package:edna/widgets/elite_loader.dart';
import 'package:material_ui/material_ui.dart';

/// How much each of [caches] holds, and a button which empties them all.
class CachePanel extends StatefulWidget {
  const CachePanel({super.key, required this.caches});

  final List<AppCache> caches;

  @override
  State<CachePanel> createState() => _CachePanelState();
}

class _CachePanelState extends State<CachePanel> {
  /// By [AppCache.id]; `null` until they are counted.
  Map<String, CacheUsage>? _usage;
  bool _busy = false;
  String? _problem;

  CacheUsage get _total => (_usage ?? const {}).values.fold(
    (entries: 0, bytes: 0),
    (final a, final b) =>
        (entries: a.entries + b.entries, bytes: a.bytes + b.bytes),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_run(clear: false));
  }

  /// Counts what is kept, after it was cleared with [clear].
  Future<void> _run({required final bool clear}) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final usage = <String, CacheUsage>{};
    String? problem;
    for (final cache in widget.caches) {
      // One which fails keeps none of the others from it.
      try {
        if (clear) await cache.clear();
      } on Object catch (error) {
        problem = '${cache.name}: $error';
      }
      try {
        usage[cache.id] = await cache.usage();
      } on Object catch (error) {
        problem = '${cache.name}: $error';
      }
    }
    if (!mounted) return;
    setState(() {
      _usage = usage;
      _problem = problem;
      _busy = false;
    });
  }

  Future<void> _clear() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(tr('Clear all caches?')),
        content: Text(
          tr('This deletes {size}. It is fetched anew when needed.', {
            'size': formatBytes(_total.bytes),
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            key: const ValueKey('caches-clear-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Clear all caches')),
          ),
        ],
      ),
    );
    if (sure == true && mounted) await _run(clear: true);
  }

  @override
  Widget build(final BuildContext context) {
    final usage = _usage;
    if (usage == null) return const Center(child: EliteLoader());
    return ListView(
      key: const ValueKey('cache-list'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      children: [
        for (final cache in widget.caches)
          _CacheTile(
            key: ValueKey('cache-${cache.id}'),
            name: cache.name,
            holds: cache.holds,
            usage: usage[cache.id],
          ),
        _CacheTile(
          key: const ValueKey('cache-total'),
          name: tr('Total'),
          usage: _total,
        ),
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(problem, style: TextStyle(color: EdnaTheme.danger)),
          ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const ValueKey('caches-clear'),
              onPressed: _busy || _total.entries == 0 && _total.bytes == 0
                  ? null
                  : _clear,
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: Text(tr('Clear all caches')),
            ),
            TextButton.icon(
              key: const ValueKey('caches-refresh'),
              onPressed: _busy ? null : () => _run(clear: false),
              icon: const Icon(Icons.refresh, size: 16),
              label: Text(tr('Read again')),
            ),
          ],
        ),
      ],
    );
  }
}

/// What one cache is and holds.
class _CacheTile extends StatelessWidget {
  const _CacheTile({
    super.key,
    required this.name,
    this.holds,
    required this.usage,
  });

  final String name;
  final String? holds;

  /// `null` if it could not be read.
  final CacheUsage? usage;

  @override
  Widget build(final BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: ShapeDecoration(
      color: EdnaTheme.orange.withValues(alpha: 0.05),
      shape: HudBorder(side: EdnaTheme.frameSide()),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: TextStyle(color: EdnaTheme.orange)),
              if (holds case final holds?)
                Text(
                  holds,
                  style: TextStyle(
                    color: EdnaTheme.label,
                    fontSize: EdnaTheme.fontSmall,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              usage == null ? '–' : formatBytes(usage!.bytes),
              style: const TextStyle(
                fontFamily: EdnaTheme.numberFontFamily,
                color: EdnaTheme.textHighEmphasis,
              ),
            ),
            if (usage case final usage?)
              Text(
                tr('Entries: {n}', {'n': formatNumber(usage.entries)}),
                style: TextStyle(
                  color: EdnaTheme.label,
                  fontSize: EdnaTheme.fontSmall,
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
