import 'package:edna/l10n/dates.dart';
import 'package:edna/app_settings.dart';
import 'package:edna/feed/feed_model.dart';
import 'package:edna/feed/feed_text.dart';
import 'package:edna/feed/feed_toasts.dart' show feedSeverityColor;
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:material_ui/material_ui.dart';

/// The notable events of the session, newest first - what EDDI would say out
/// loud, see `FeedTracker`.
class FeedPage extends StatelessWidget {
  const FeedPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, EdnaAppSettings()]),
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          return FeedView(
            entries: session.feed,
            hidden: EdnaAppSettings().feedHidden,
          );
        },
      ),
    );
  }
}

class FeedView extends StatefulWidget {
  const FeedView({super.key, required this.entries, this.hidden = const {}});

  final List<FeedEntry> entries;

  /// The categories this device leaves out for good, see
  /// `EdnaAppSettings.feedHidden`.
  final Set<String> hidden;

  @override
  State<FeedView> createState() => _FeedViewState();
}

class _FeedViewState extends State<FeedView> {
  /// The category the player narrowed the feed to, if any.
  FeedCategory? _only;

  @override
  Widget build(final BuildContext context) {
    final entries = [
      for (final e in widget.entries.reversed)
        if (!widget.hidden.contains(e.category.name) &&
            (_only == null || e.category == _only))
          e,
    ];
    final present = {for (final e in widget.entries) e.category};
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final c in FeedCategory.values)
                      if (present.contains(c) &&
                          !widget.hidden.contains(c.name))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            key: ValueKey('feed-only-${c.name}'),
                            avatar: Icon(feedCategoryIcon(c), size: 16),
                            label: Text(feedCategoryName(c)),
                            selected: _only == c,
                            onSelected: (on) =>
                                setState(() => _only = on ? c : null),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('feed-settings'),
              tooltip: tr('What the feed shows on this device'),
              icon: const Icon(Icons.tune),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const FeedSettingsDialog(),
              ),
            ),
          ],
        ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      tr('Nothing notable has happened in this session yet.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: EdnaTheme.label),
                    ),
                  ),
                )
              : ListView.builder(
                  key: const PageStorageKey('feed'),
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: entries.length,
                  itemBuilder: (context, i) => _EntryRow(entry: entries[i]),
                ),
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final FeedEntry entry;

  @override
  Widget build(final BuildContext context) {
    final color = feedSeverityColor(entry.severity);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Text(
              formatClock(entry.at),
              style: TextStyle(color: EdnaTheme.label),
            ),
          ),
          Icon(feedCategoryIcon(entry.category), size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              feedText(entry),
              key: ValueKey('feed-${entry.id}'),
              style: TextStyle(
                color: entry.severity == FeedSeverity.info ? null : color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Per category: toast or not, in the feed or not - on this device.
class FeedSettingsDialog extends StatelessWidget {
  const FeedSettingsDialog({super.key});

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: EdnaAppSettings(),
    builder: (context, _) {
      final settings = EdnaAppSettings();
      final noToast = settings.feedNoToast;
      final hidden = settings.feedHidden;
      return AlertDialog(
        title: Text(tr('Feed on this device')),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              Row(
                children: [
                  const Expanded(child: SizedBox.shrink()),
                  SizedBox(
                    width: 64,
                    child: Text(tr('Toast'), textAlign: TextAlign.center),
                  ),
                  SizedBox(
                    width: 64,
                    child: Text(tr('Feed'), textAlign: TextAlign.center),
                  ),
                ],
              ),
              for (final c in FeedCategory.values)
                Row(
                  children: [
                    Icon(feedCategoryIcon(c), size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(feedCategoryName(c))),
                    SizedBox(
                      width: 64,
                      child: !c.supportsToasts
                          ? null
                          : HudToggle(
                              key: ValueKey('toast-${c.name}'),
                              value: !noToast.contains(c.name),
                              onChanged: (on) => settings.feedNoToast = on
                                  ? ({...noToast}..remove(c.name))
                                  : ({...noToast}..add(c.name)),
                            ),
                    ),
                    SizedBox(
                      width: 64,
                      child: HudToggle(
                        key: ValueKey('show-${c.name}'),
                        value: !hidden.contains(c.name),
                        onChanged: (on) => settings.feedHidden = on
                            ? ({...hidden}..remove(c.name))
                            : ({...hidden}..add(c.name)),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Close')),
          ),
        ],
      );
    },
  );
}
