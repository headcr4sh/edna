import 'package:edna/emergency/open_link.dart';
import 'package:edna/codex/codex.dart';
import 'package:edna/codex/codex_detail_page.dart';
import 'package:edna/codex/codex_log.dart';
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
typedef CodexNow = ({String title, CodexEntry entry});

/// The Codex: the ships, modules, engineering, materials, commodities, the
/// entries of the codex of the game and the terms of the galaxy, and what
/// the player deals with right now, each a link to its article on the Elite
/// Dangerous Wiki, opened in the browser.
class CodexPage extends StatelessWidget {
  const CodexPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) =>
            CodexView(now: nowOf(session), log: session.codexLog),
      ),
    );
  }

  /// The ship, the system and its main star, as far as they are known.
  static List<CodexNow> nowOf(final SessionStorage session) {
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
          entry: CodexEntry(CodexKind.ship, shipTypeName(ship)),
        ),
      if (system != null && system.isNotEmpty)
        (title: tr('This system'), entry: CodexEntry.other(system)),
      if (star != null && star.isNotEmpty)
        (title: tr('Its star'), entry: CodexEntry.other(star)),
      // Only while it is of the system the commander is in.
      if (session.powerplay.system case final p?
          when p.system == system && (p.controllingPower ?? '').isNotEmpty)
        (
          title: tr('Power of this system'),
          entry: CodexEntry.other(p.controllingPower!),
        ),
      if (session.cmdr?.powerplay?.power case final power?
          when power.isNotEmpty)
        (title: tr('Your power'), entry: CodexEntry.other(power)),
    ];
  }
}

class CodexView extends StatefulWidget {
  const CodexView({
    super.key,
    this.now = const [],
    this.onOpen = openLink,
    this.materials,
    this.log = const CodexLog(),
  });

  final List<CodexNow> now;
  final Future<bool> Function(Uri url) onOpen;

  /// How many of each material the commander has, see [ownedMaterials].
  final Map<String, int>? materials;

  /// What the commander logged in the codex of the game.
  final CodexLog log;

  @override
  State<CodexView> createState() => _CodexViewState();
}

class _CodexViewState extends State<CodexView> {
  late List<CodexEntry> _entries = codexEntries(log: widget.log);
  final _query = TextEditingController();
  final Set<CodexKind> _kinds = {};

  /// Whether only the entries of the codex the commander logged are shown.
  bool _logged = false;

  @override
  void didUpdateWidget(final CodexView old) {
    super.didUpdateWidget(old);
    if (!identical(old.log, widget.log)) {
      _entries = codexEntries(log: widget.log);
    }
  }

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
    final log = widget.log;
    final found = searchCodex(
      _entries,
      query,
      kinds: _logged ? const {CodexKind.codex} : _kinds,
    ).where((e) => !_logged || log.finds.containsKey(e.entryId)).toList();
    final text = Theme.of(context).textTheme;
    final head = <Widget>[
      Padding(
        padding: HudSearch.padding,
        child: Row(
          children: [
            Expanded(
              child: HudSearchField(
                key: const ValueKey('codex-search'),
                controller: _query,
                hintText: tr('Search the codex'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: HudSearch.gap),
            HudToolButton(
              key: const ValueKey('codex-wiki'),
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
            for (final kind in CodexKind.listed)
              FilterChip(
                key: ValueKey('codex-kind-${kind.name}'),
                label: Text(codexKindName(kind)),
                selected: !_logged && _kinds.contains(kind),
                onSelected: (final on) => setState(() {
                  _logged = false;
                  on ? _kinds.add(kind) : _kinds.remove(kind);
                }),
              ),
            if (!log.isEmpty)
              FilterChip(
                key: const ValueKey('codex-logged'),
                label: Text(tr('Logged by you ({n})', {'n': log.finds.length})),
                selected: _logged,
                onSelected: (final on) => setState(() => _logged = on),
              ),
          ],
        ),
      ),
      if (query.isEmpty && widget.now.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: EdnaPanel(
            key: const ValueKey('codex-now'),
            title: tr('Right now'),
            children: [
              for (final n in widget.now)
                _tile(n.entry, n.title, key: 'codex-now-${n.title}'),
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
    final foot = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Text(
            tr(
              'Articles open in your browser on the Elite Dangerous Wiki, written '
              'by players on Fandom; E.D.N.A. does not read them. The lists come '
              "from EDCD's FDevIDs, the stats and engineering from EDCD's "
              'coriolis-data: game data of Frontier Developments plc. On-foot '
              'engineering, technology brokers, places and German names come '
              'from EDEngineer by Max, the entries of the codex from the Canonn '
              'Interstellar Research Group, what you logged from your journal.',
            ),
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: EdnaTheme.textDisabled),
          ),
        ),
        CodexSourceLinks(
          sources: const [
            wikiSource,
            fdevIdsSource,
            coriolisSource,
            edEngineerSource,
            canonnSource,
          ],
          onOpen: widget.onOpen,
        ),
      ],
    );

    return ListView.builder(
      key: const PageStorageKey('codex'),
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
              codexKindName(e.kind),
              if (e.detail.isNotEmpty) e.detail,
              if (e.shown != e.name) e.name,
            ].join(' · '),
            key: 'codex-${e.kind.name}-${e.id ?? e.name}',
          ),
        );
      },
    );
  }

  Widget _tile(
    final CodexEntry entry,
    final String subtitle, {
    required final String key,
  }) => ListTile(
    key: ValueKey(key),
    dense: true,
    title: Text(entry.shown),
    subtitle: Text(subtitle),
    trailing: Icon(
      entry.hasDetails ? Icons.chevron_right : Icons.open_in_new,
      size: 18,
      color: EdnaTheme.label,
    ),
    onTap: () => entry.hasDetails
        ? openCodexEntry(
            context,
            entry,
            onOpen: widget.onOpen,
            materials: widget.materials,
            log: widget.log,
          )
        : _open(entry.name),
  );
}
