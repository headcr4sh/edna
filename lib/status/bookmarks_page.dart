import 'package:edna/galaxy_map/bookmark_commands.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The places the player wants to find again.
class BookmarksPage extends StatelessWidget {
  const BookmarksPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    final journal = PlayerJournal();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, journal]),
        builder: (final context, _) {
          final status = journal.status;
          return BookmarksView(
            bookmarks: session.bookmarks,
            near: nearBookmarks(
              session.bookmarks,
              systemAddress: session.currentGalaxySystem?.addressKey,
              body: status.bodyName,
              latitude: status.latitude,
              longitude: status.longitude,
              planetRadius: status.planetRadius,
            ),
            here: session.currentGalaxySystem?.addressKey == null
                ? null
                : session.currentGalaxySystem?.name,
            onShow: (bookmark) => showSystemOnGalaxyMap(
              bookmark.name,
              address: bookmark.systemAddress,
            ),
          );
        },
      ),
    );
  }
}

class BookmarksView extends StatefulWidget {
  const BookmarksView({
    super.key,
    required this.bookmarks,
    this.near = const [],
    this.here,
    this.onShow,
    this.run,
  });

  final List<Bookmark> bookmarks;

  /// The surface bookmarks the player is near, with the distance in meters.
  final List<(Bookmark, double)> near;

  /// The system the player is in, `null` if not known.
  final String? here;
  final ValueChanged<Bookmark>? onShow;
  final Future<void> Function(BookmarkOp op, Map<String, Object?> params)? run;

  @override
  State<BookmarksView> createState() => _BookmarksViewState();
}

class _BookmarksViewState extends State<BookmarksView> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(final BookmarkOp op, final Map<String, Object?> p) async {
    try {
      await (widget.run ?? BookmarkCommands.instance.run)(op, p);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  static IconData _icon(final BookmarkKind k) => switch (k) {
    BookmarkKind.system => Icons.public,
    BookmarkKind.station => Icons.apartment,
    BookmarkKind.surface => Icons.place,
  };

  @override
  Widget build(final BuildContext context) => ListView(
    key: const PageStorageKey('bookmarks'),
    padding: const EdgeInsets.all(12),
    children: [
      for (final (b, meters) in widget.near)
        Card(
          key: ValueKey('near-${b.id}'),
          color: EdnaTheme.orange.withValues(alpha: 0.15),
          child: ListTile(
            leading: Icon(Icons.near_me, color: EdnaTheme.orange),
            title: Text(tr('Near bookmark: {name}', {'name': b.name})),
            subtitle: b.kind == BookmarkKind.system
                ? null
                : Text(
                    tr('{distance} m away', {
                      'distance': formatNumber(meters.round()),
                    }),
                  ),
          ),
        ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('bookmark-name'),
                controller: _name,
                decoration: InputDecoration(
                  labelText: tr('Name of the bookmark'),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const ValueKey('bookmark-here'),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: Text(tr('Bookmark where I am')),
                  onPressed: widget.here == null
                      ? null
                      : () async {
                          await _run(BookmarkOp.add, {
                            'name': _name.text.trim().isEmpty
                                ? widget.here
                                : _name.text.trim(),
                            'here': true,
                          });
                          _name.clear();
                        },
                ),
              ),
            ],
          ),
        ),
      ),
      if (widget.bookmarks.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            tr('No bookmarks yet.'),
            key: const ValueKey('bookmarks-empty'),
            style: TextStyle(color: EdnaTheme.label),
          ),
        ),
      for (final b in widget.bookmarks)
        ListTile(
          key: ValueKey('bookmark-${b.id}'),
          leading: Icon(_icon(b.kind)),
          title: Text(b.name),
          subtitle: b.kind == BookmarkKind.system
              ? null
              : Text(
                  [
                    ?b.station,
                    if (b.kind == BookmarkKind.surface)
                      '${b.body ?? ''} ${b.latitude!.toStringAsFixed(3)}, ${b.longitude!.toStringAsFixed(3)}'
                          .trim(),
                  ].join(' · '),
                ),
          onTap: widget.onShow == null ? null : () => widget.onShow!(b),
          trailing: IconButton(
            key: ValueKey('remove-${b.id}'),
            tooltip: tr('Remove'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _run(BookmarkOp.remove, {'id': b.id}),
          ),
        ),
    ],
  );
}
