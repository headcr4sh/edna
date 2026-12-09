import 'package:edna/emergency/open_link.dart';
import 'package:edna/encyclopedia/encyclopedia.dart';
import 'package:edna/encyclopedia/encyclopedia_detail_page.dart';
import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/hud_search.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// What the player is dealing with right now: a [title] and the [entry]
/// to open for it.
typedef EncyclopediaNow = ({String title, EncyclopediaEntry entry});

/// The Encyclopedia: the ships, modules, materials and commodities of the
/// game, and what the player deals with right now, each a link to its
/// article on the Elite Dangerous Wiki, opened in the browser.
class EncyclopediaPage extends StatelessWidget {
  const EncyclopediaPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => EncyclopediaView(now: nowOf(session)),
      ),
    );
  }

  /// The ship, the system and its main star, as far as they are known.
  static List<EncyclopediaNow> nowOf(final SessionStorage session) {
    final ship = session.cmdr?.ship?.type;
    final system = session.fsdJump?.starsystem ?? session.location?.starsystem;
    final map = session.systemMap;
    final star = map != null && map.name == system
        ? map.bodies.where((final b) => b.isMainStar).firstOrNull?.subType
        : null;
    return [
      if (ship != null && ship.isNotEmpty)
        (
          title: tr('Your ship'),
          entry: EncyclopediaEntry(EncyclopediaKind.ship, shipTypeName(ship)),
        ),
      if (system != null && system.isNotEmpty)
        (title: tr('This system'), entry: EncyclopediaEntry.other(system)),
      if (star != null && star.isNotEmpty)
        (title: tr('Its star'), entry: EncyclopediaEntry.other(star)),
    ];
  }
}

class EncyclopediaView extends StatefulWidget {
  const EncyclopediaView({
    super.key,
    this.now = const [],
    this.onOpen = openLink,
    this.materials,
  });

  final List<EncyclopediaNow> now;
  final Future<bool> Function(Uri url) onOpen;

  /// How many of each material the commander has, see [ownedMaterials].
  final Map<String, int>? materials;

  @override
  State<EncyclopediaView> createState() => _EncyclopediaViewState();
}

class _EncyclopediaViewState extends State<EncyclopediaView> {
  static final List<EncyclopediaEntry> _entries = encyclopediaEntries();
  final _query = TextEditingController();
  final Set<EncyclopediaKind> _kinds = {};

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _open(final String term) async {
    final url = wikiLink(term);
    if (await widget.onOpen(url) || !mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr('Could not open {url}', {'url': url.toString()})),
          action: SnackBarAction(
            label: tr('Copy'),
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: url.toString())),
          ),
        ),
      );
  }

  @override
  Widget build(final BuildContext context) {
    final query = _query.text.trim();
    final found = searchEncyclopedia(_entries, query, kinds: _kinds).toList();
    final text = Theme.of(context).textTheme;
    final head = <Widget>[
      Padding(
        padding: HudSearch.padding,
        child: Row(
          children: [
            Expanded(
              child: HudSearchField(
                key: const ValueKey('encyclopedia-search'),
                controller: _query,
                hintText: tr('Ships, modules, materials, commodities'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: HudSearch.gap),
            HudToolButton(
              key: const ValueKey('encyclopedia-wiki'),
              icon: Icons.open_in_new,
              tooltip: query.isEmpty
                  ? tr('Open the Elite Dangerous Wiki')
                  : tr('Search the wiki for "{query}"', {'query': query}),
              onPressed: () => _open(query),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final kind in EncyclopediaKind.listed)
              FilterChip(
                key: ValueKey('encyclopedia-kind-${kind.name}'),
                label: Text(encyclopediaKindName(kind)),
                selected: _kinds.contains(kind),
                onSelected: (final on) =>
                    setState(() => on ? _kinds.add(kind) : _kinds.remove(kind)),
              ),
          ],
        ),
      ),
      if (query.isEmpty && widget.now.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: EdnaPanel(
            key: const ValueKey('encyclopedia-now'),
            title: tr('Right now'),
            children: [
              for (final n in widget.now)
                _tile(n.entry, n.title, key: 'encyclopedia-now-${n.title}'),
            ],
          ),
        ),
      if (found.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr(
              'Not in these lists. The button next to the search field '
              'searches the wiki.',
            ),
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: EdnaTheme.textDisabled),
          ),
        ),
    ];
    final foot = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Text(
        tr(
          'Articles open in your browser on the Elite Dangerous Wiki, written '
          'by players on Fandom; E.D.N.A. does not read them. The lists come '
          "from EDCD's FDevIDs, the stats and engineering from EDCD's "
          'coriolis-data: game data of Frontier Developments plc.',
        ),
        textAlign: TextAlign.center,
        style: text.bodySmall?.copyWith(color: EdnaTheme.textDisabled),
      ),
    );
    return ListView.builder(
      key: const PageStorageKey('encyclopedia'),
      itemCount: head.length + found.length + 1,
      itemBuilder: (final context, final i) {
        if (i < head.length) return head[i];
        if (i == head.length + found.length) return foot;
        final e = found[i - head.length];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _tile(
            e,
            [
              encyclopediaKindName(e.kind),
              if (e.detail.isNotEmpty) e.detail,
            ].join(' · '),
            key: 'encyclopedia-${e.kind.name}-${e.id ?? e.name}',
          ),
        );
      },
    );
  }

  Widget _tile(
    final EncyclopediaEntry entry,
    final String subtitle, {
    required final String key,
  }) => ListTile(
    key: ValueKey(key),
    dense: true,
    title: Text(entry.name),
    subtitle: Text(subtitle),
    trailing: Icon(
      entry.hasDetails ? Icons.chevron_right : Icons.open_in_new,
      size: 18,
      color: EdnaTheme.label,
    ),
    onTap: () => entry.hasDetails
        ? openEncyclopediaEntry(
            context,
            entry,
            onOpen: widget.onOpen,
            materials: widget.materials,
          )
        : _open(entry.name),
  );
}
