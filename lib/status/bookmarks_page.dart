import 'package:edna/galaxy_map/bookmark_commands.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/view/bookmark_colors.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart'
    show showSystemOnGalaxyMap, showSystemOnSystemMap;
import 'package:edna/exploration/survey_tracker.dart' show SurveyGenus;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/hud_filter_panel.dart';
import 'package:edna/widgets/hud_search.dart';
import 'package:material_ui/material_ui.dart';

/// The name of bookmark category [index]: the player's, else "Category #n".
String bookmarkCategoryName(final int index, final List<String?> names) =>
    (index < names.length ? names[index] : null) ??
    tr('Category #{number}', {'number': index + 1});

/// Something a bookmark can be made of: its kind, how the dialog names it
/// and what goes to the server, see `BookmarkOp.add`.
typedef BookmarkTarget = ({
  BookmarkKind kind,
  String label,
  Map<String, Object?> params,
});

/// What [kind] is called.
String bookmarkKindName(final BookmarkKind kind) => switch (kind) {
  BookmarkKind.system => tr('System'),
  BookmarkKind.body => tr('Body'),
  BookmarkKind.ring => tr('Ring'),
  BookmarkKind.station => tr('Station'),
  BookmarkKind.settlement => tr('Settlement'),
  BookmarkKind.constructionSite => tr('Construction site'),
  BookmarkKind.surface => tr('Surface spot'),
  BookmarkKind.organic => tr('Biological find'),
  BookmarkKind.codex => tr('Codex entry'),
};

IconData bookmarkKindIcon(final BookmarkKind kind) => switch (kind) {
  BookmarkKind.system => Icons.public,
  BookmarkKind.body => Icons.circle_outlined,
  BookmarkKind.ring => Icons.blur_circular,
  BookmarkKind.station => Icons.apartment,
  BookmarkKind.settlement => Icons.holiday_village_outlined,
  BookmarkKind.constructionSite => Icons.construction,
  BookmarkKind.surface => Icons.place,
  BookmarkKind.organic => Icons.eco_outlined,
  BookmarkKind.codex => Icons.menu_book_outlined,
};

/// Asks which of [targets] to bookmark, with a comment and a category, and
/// bookmarks it; nothing when cancelled.
Future<void> bookmarkTargets(
  final BuildContext context,
  final List<BookmarkTarget> targets, {
  final Future<void> Function(BookmarkOp op, Map<String, Object?> params)? run,
  final List<String?>? categories,
}) async {
  if (targets.isEmpty) return;
  final chosen = await showDialog<_Choice>(
    context: context,
    builder: (_) => _BookmarkDialog(
      title: tr('Add Bookmark'),
      targets: targets,
      categories: categories ?? SessionStorage().bookmarkCategories,
    ),
  );
  if (chosen == null) return;
  final params = {
    ...chosen.target.params,
    'kind': chosen.target.kind.name,
    'customName': chosen.customName,
    'comment': chosen.comment,
    'category': chosen.category,
  };
  try {
    await (run ?? BookmarkCommands.instance.run)(BookmarkOp.add, params);
  } on Object catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text('$error')));
  }
}

/// A button which bookmarks one of [targets], see [bookmarkTargets].
class BookmarkButton extends StatelessWidget {
  const BookmarkButton({super.key, required this.targets});

  final List<BookmarkTarget> targets;

  @override
  Widget build(final BuildContext context) => IconButton(
    tooltip: tr('Add Bookmark'),
    icon: const Icon(Icons.bookmark_add_outlined),
    onPressed: targets.isEmpty ? null : () => bookmarkTargets(context, targets),
  );
}

/// What the player can bookmark where they are: the system, the body they
/// are near, the spot and the species there on a surface, what they are
/// docked at. The server makes the bookmark from what it knows.
List<BookmarkTarget> bookmarkTargetsHere(
  final SessionStorage session,
  final Status status,
) {
  final system = session.currentGalaxySystem;
  if (system?.addressKey == null) return const [];
  BookmarkTarget here(
    final BookmarkKind kind,
    final String label, [
    final String? detail,
  ]) => (kind: kind, label: label, params: {'here': true, 'detail': ?detail});
  final body = status.bodyName ?? session.systemMap?.approachedBody?.name;
  final onSurface =
      status.hasLatLong && status.latitude != null && status.longitude != null;
  final genera = onSurface
      ? session.survey.bodies
                .where((b) => b.name == body)
                .firstOrNull
                ?.genuses ??
            const []
      : const <SurveyGenus>[];
  final stationKind = stationBookmarkKind(
    session.docked?.stationtype ?? session.location?.stationtype,
    session.station.station,
  );
  return [
    here(BookmarkKind.system, system!.name),
    if (status.docked && stationKind != null)
      here(stationKind, session.station.station ?? tr('Where I am docked')),
    if (body != null) here(BookmarkKind.body, body),
    if (onSurface)
      here(
        BookmarkKind.surface,
        '${body ?? ''} ${status.latitude!.toStringAsFixed(3)}, '
                '${status.longitude!.toStringAsFixed(3)}'
            .trim(),
      ),
    for (final genus in genera)
      here(
        BookmarkKind.organic,
        genus.identifiedName ?? genus.name,
        genus.identifiedName ?? genus.name,
      ),
  ];
}

/// Open the exact destination when the bookmark identifies one.
void showBookmark(Bookmark bookmark) {
  final name = bookmark.system ?? '';
  if (bookmark.kind.isStation ||
      bookmark.body != null ||
      bookmark.bodyId != null) {
    showSystemOnSystemMap(
      name,
      address: bookmark.systemAddress,
      body: bookmark.body,
      bodyId: bookmark.bodyId,
      marketId: bookmark.marketId,
    );
  } else {
    showSystemOnGalaxyMap(name, address: bookmark.systemAddress);
  }
}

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
            categories: session.bookmarkCategories,
            near: nearBookmarks(
              session.bookmarks,
              systemAddress: session.currentGalaxySystem?.addressKey,
              body: status.bodyName,
              latitude: status.latitude,
              longitude: status.longitude,
              planetRadius: status.planetRadius,
            ),
            here: bookmarkTargetsHere(session, status),
            onShow: showBookmark,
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
    this.categories = const [],
    this.near = const [],
    this.here = const [],
    this.onShow,
    this.run,
  });

  final List<Bookmark> bookmarks;

  /// The names the player gave the categories, see
  /// `bookmarkCategoriesFromJson`.
  final List<String?> categories;

  /// The surface bookmarks the player is near, with the distance in meters.
  final List<(Bookmark, double)> near;

  /// What can be bookmarked where the player is, see
  /// [bookmarkTargetsHere].
  final List<BookmarkTarget> here;

  final ValueChanged<Bookmark>? onShow;
  final Future<void> Function(BookmarkOp op, Map<String, Object?> params)? run;

  @override
  State<BookmarksView> createState() => _BookmarksViewState();
}

class _BookmarksViewState extends State<BookmarksView> {
  final _search = TextEditingController();
  final Set<int> _hidden = {};
  bool _filtersOpen = false;

  @override
  void dispose() {
    _search.dispose();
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

  String _name(final int category) =>
      bookmarkCategoryName(category, widget.categories);

  Future<void> _add() => bookmarkTargets(
    context,
    widget.here,
    run: widget.run,
    categories: widget.categories,
  );

  Future<void> _edit(final Bookmark b) async {
    final chosen = await showDialog<_Choice>(
      context: context,
      builder: (_) => _BookmarkDialog(
        title: tr('Edit bookmark'),
        targets: [(kind: b.kind, label: _location(b), params: const {})],
        customName: _title(b),
        comment: b.comment ?? '',
        category: b.category,
        categories: widget.categories,
      ),
    );
    if (chosen == null) return;
    await _run(BookmarkOp.update, {
      'id': b.id,
      'customName': chosen.customName,
      'comment': chosen.comment,
      'category': chosen.category,
    });
  }

  Future<void> _renameCategories() async {
    setState(() => _filtersOpen = false);
    final names = await showDialog<List<String>>(
      context: context,
      builder: (_) => _CategoriesDialog(categories: widget.categories),
    );
    if (names != null) await _run(BookmarkOp.categories, {'names': names});
  }

  /// Where [b] is: system, then station, body or ring, the position on a
  /// surface and the species or codex entry.
  String _location(final Bookmark b) {
    final system = b.system ?? tr('Unknown system');
    return [
      system,
      ?b.station,
      if (!b.kind.isStation && b.body != null)
        b.hasPosition
            ? '${b.body} ${b.latitude!.toStringAsFixed(3)}, '
                  '${b.longitude!.toStringAsFixed(3)}'
            : b.body!,
      ?b.detail,
    ].join(' · ');
  }

  // Older bookmarks have no separate title.
  String _title(Bookmark b) => b.customName ?? _location(b);

  String? _subtitle(Bookmark b) {
    final location = _location(b);
    if (b.customName == null || b.customName == location) return b.comment;
    return [location, ?b.comment].join('\n');
  }

  bool _matches(final Bookmark b, final String query) =>
      !_hidden.contains(b.category) &&
      (query.isEmpty ||
          [
            ?b.system,
            ?b.station,
            ?b.body,
            ?b.detail,
            ?b.customName,
            ?b.comment,
            _name(b.category),
            bookmarkKindName(b.kind),
          ].any((text) => text.toLowerCase().contains(query)));

  List<Widget> _filters() => [
    HudFilterSection(tr('Categories')),
    for (var i = 0; i < bookmarkCategoryCount; i++)
      HudFilterToggle(
        key: ValueKey('bookmark-filter-$i'),
        leading: _Dot(bookmarkCategoryColor(i)),
        label: _name(i),
        value: !_hidden.contains(i),
        onChanged: (show) => setState(() {
          if (show) {
            _hidden.remove(i);
          } else {
            _hidden.add(i);
          }
        }),
      ),
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('bookmark-categories'),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: Text(tr('Rename categories')),
          onPressed: _renameCategories,
        ),
      ),
    ),
  ];

  @override
  Widget build(final BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final b in widget.bookmarks)
        if (_matches(b, query)) b,
    ];
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Padding(
          padding: HudSearch.padding,
          child: Row(
            spacing: HudSearch.gap,
            children: [
              Expanded(
                child: HudSearchField(
                  key: const ValueKey('bookmark-search'),
                  controller: _search,
                  hintText: tr('Search bookmarks'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              HudToolButton(
                key: const ValueKey('bookmark-filters'),
                icon: _hidden.isEmpty ? Icons.filter_list : Icons.filter_alt,
                tooltip: tr('Filters'),
                onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
              ),
              HudToolButton(
                key: const ValueKey('bookmark-here'),
                icon: Icons.bookmark_add_outlined,
                tooltip: tr('Bookmark where I am'),
                onPressed: widget.here.isEmpty ? null : _add,
              ),
            ],
          ),
        ),
        Expanded(
          child: HudFilterOverlay(
            open: _filtersOpen,
            filters: _filters(),
            onClose: () => setState(() => _filtersOpen = false),
            child: ListView(
              key: const PageStorageKey('bookmarks'),
              padding: const EdgeInsets.all(12),
              children: [
                for (final (b, meters) in widget.near)
                  Card(
                    key: ValueKey('near-${b.id}'),
                    color: EdnaTheme.orange.withValues(alpha: 0.15),
                    child: ListTile(
                      leading: Icon(Icons.near_me, color: EdnaTheme.orange),
                      title: Text(
                        tr('Near bookmark: {name}', {
                          'name': b.customName ?? b.comment ?? _location(b),
                        }),
                      ),
                      subtitle: !b.hasPosition
                          ? null
                          : Text(
                              tr('{distance} m away', {
                                'distance': formatNumber(meters.round()),
                              }),
                            ),
                    ),
                  ),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      widget.bookmarks.isEmpty
                          ? tr('No bookmarks yet.')
                          : tr('No bookmark matches.'),
                      key: const ValueKey('bookmarks-empty'),
                      style: TextStyle(color: EdnaTheme.label),
                    ),
                  ),
                for (final b in shown)
                  ListTile(
                    key: ValueKey('bookmark-${b.id}'),
                    leading: Tooltip(
                      message:
                          '${bookmarkKindName(b.kind)} · '
                          '${_name(b.category)}',
                      child: Icon(
                        bookmarkKindIcon(b.kind),
                        color: bookmarkCategoryColor(b.category),
                      ),
                    ),
                    title: Text(_title(b)),
                    subtitle: switch (_subtitle(b)) {
                      null => null,
                      final subtitle => Text(
                        subtitle,
                        style: text.bodyMedium?.copyWith(
                          color: EdnaTheme.textHighEmphasis,
                        ),
                      ),
                    },
                    onTap: widget.onShow == null
                        ? null
                        : () => widget.onShow!(b),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: ValueKey('edit-${b.id}'),
                          tooltip: tr('Edit'),
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(b),
                        ),
                        IconButton(
                          key: ValueKey('remove-${b.id}'),
                          tooltip: tr('Remove'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () =>
                              _run(BookmarkOp.remove, {'id': b.id}),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A small dot in the colour of a category.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(final BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// What [_BookmarkDialog] pops: the target chosen, the name, comment and the
/// category.
typedef _Choice = ({
  BookmarkTarget target,
  String customName,
  String comment,
  int category,
});

/// Asks which of [targets] to bookmark - if more than one - with a comment
/// and a category; pops the [_Choice], or nothing when cancelled.
class _BookmarkDialog extends StatefulWidget {
  const _BookmarkDialog({
    required this.title,
    required this.targets,
    required this.categories,
    this.customName,
    this.comment = '',
    this.category = 0,
  });

  final String title;
  final List<BookmarkTarget> targets;
  final List<String?> categories;
  final String? customName;
  final String comment;
  final int category;

  @override
  State<_BookmarkDialog> createState() => _BookmarkDialogState();
}

class _BookmarkDialogState extends State<_BookmarkDialog> {
  late final _customName = TextEditingController(
    text: widget.customName ?? widget.targets[_target].label,
  );
  late final _comment = TextEditingController(text: widget.comment);
  late int _category = widget.category;
  // The most particular of where the player is, by default.
  late int _target = widget.targets.length - 1;

  @override
  void dispose() {
    _customName.dispose();
    _comment.dispose();
    super.dispose();
  }

  void _changeTarget(int? index) {
    if (index == null) return;
    if (_customName.text == widget.targets[_target].label) {
      _customName.text = widget.targets[index].label;
    }
    setState(() => _target = index);
  }

  void _save() {
    final name = _customName.text.trim();
    if (name.isEmpty) return;
    Navigator.pop<_Choice>(context, (
      target: widget.targets[_target],
      customName: name,
      comment: _comment.text.trim(),
      category: _category,
    ));
  }

  @override
  Widget build(final BuildContext context) {
    final target = widget.targets[_target];
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.targets.length == 1)
                Row(
                  children: [
                    Icon(bookmarkKindIcon(target.kind), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        target.label,
                        style: TextStyle(color: EdnaTheme.label),
                      ),
                    ),
                  ],
                )
              else
                RadioGroup<int>(
                  groupValue: _target,
                  onChanged: _changeTarget,
                  child: Column(
                    children: [
                      for (final (i, t) in widget.targets.indexed)
                        RadioListTile<int>(
                          key: ValueKey('bookmark-target-$i'),
                          value: i,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(bookmarkKindIcon(t.kind)),
                          title: Text(t.label),
                          subtitle: Text(bookmarkKindName(t.kind)),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('bookmark-name'),
                controller: _customName,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: tr('Name'),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('bookmark-comment'),
                controller: _comment,
                decoration: InputDecoration(
                  labelText: tr('Comment (optional)'),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < bookmarkCategoryCount; i++)
                    ChoiceChip(
                      key: ValueKey('bookmark-category-$i'),
                      avatar: _Dot(bookmarkCategoryColor(i)),
                      label: Text(bookmarkCategoryName(i, widget.categories)),
                      selected: _category == i,
                      onSelected: (_) => setState(() => _category = i),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        ValueListenableBuilder(
          valueListenable: _customName,
          builder: (_, value, _) => FilledButton(
            key: const ValueKey('bookmark-save'),
            onPressed: value.text.trim().isEmpty ? null : _save,
            child: Text(tr('Save')),
          ),
        ),
      ],
    );
  }
}

/// Renames the categories; an empty name is the default one again.
class _CategoriesDialog extends StatefulWidget {
  const _CategoriesDialog({required this.categories});

  final List<String?> categories;

  @override
  State<_CategoriesDialog> createState() => _CategoriesDialogState();
}

class _CategoriesDialogState extends State<_CategoriesDialog> {
  late final _names = [
    for (var i = 0; i < bookmarkCategoryCount; i++)
      TextEditingController(
        text: i < widget.categories.length ? widget.categories[i] ?? '' : '',
      ),
  ];

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => AlertDialog(
    title: Text(tr('Rename categories')),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < bookmarkCategoryCount; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: TextField(
                  key: ValueKey('category-name-$i'),
                  controller: _names[i],
                  decoration: InputDecoration(
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(14),
                      child: _Dot(bookmarkCategoryColor(i)),
                    ),
                    prefixIconConstraints: const BoxConstraints(),
                    hintText: bookmarkCategoryName(i, const []),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancel')),
      ),
      FilledButton(
        key: const ValueKey('categories-save'),
        onPressed: () =>
            Navigator.pop(context, [for (final c in _names) c.text.trim()]),
        child: Text(tr('Save')),
      ),
    ],
  );
}
