import 'package:edna/emergency/open_link.dart';
import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/codex/codex_log.dart';
import 'package:edna/codex/coriolis.dart';
import 'package:edna/codex/coriolis_catalogue.dart'
    show coriolisAsOf, coriolisModules;
import 'package:edna/codex/codex.dart';
import 'package:edna/codex/edengineer_catalogue.dart';
import 'package:edna/l10n/dates.dart' show formatDate;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/galaxy_map/bookmarks.dart' show BookmarkKind;
import 'package:edna/status/bookmarks_page.dart' show BookmarkButton;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Opens [entry]: its stats in E.D.N.A. where it has them, its article on
/// the wiki otherwise.
Future<void> openCodexEntry(
  final BuildContext context,
  final CodexEntry entry, {
  final Future<bool> Function(Uri url) onOpen = openLink,
  final Map<String, int>? materials,
  final CodexLog? log,
}) async {
  if (!entry.hasDetails) {
    await onOpen(wikiLink(entry.name));
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CodexDetailPage(
        entry: entry,
        onOpen: onOpen,
        materials: materials,
        log: log,
      ),
    ),
  );
}

/// [name] as a key of [ownedMaterials]: lower case, letters and digits only,
/// which makes `Health Monitor` and the journal's `healthmonitor` one.
String ownedKey(final String name) =>
    name.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

/// How many of each material of the ship and each good of the ship locker
/// and the backpack the commander has, by [ownedKey]. Empty while the
/// journal has not told.
Map<String, int> ownedMaterials() {
  final session = SessionStorage();
  final owned = <String, int>{
    for (final s in session.shipMaterials) ownedKey(s.title): s.count,
  };
  for (final s in [...session.locker.shipLocker, ...session.locker.backpack]) {
    final key = ownedKey(s.name);
    owned[key] = (owned[key] ?? 0) + s.count;
  }
  return owned;
}

/// What E.D.N.A. knows of an entry of the codex: the stats of ships and
/// modules and the engineering from coriolis-data, the engineering on foot,
/// the technology brokers and where things are found from EDEngineer, the
/// entries of the codex of the game from Canonn and the journal. The wiki
/// is a tap away for what has changed since.
class CodexDetailPage extends StatelessWidget {
  const CodexDetailPage({
    super.key,
    required this.entry,
    this.onOpen = openLink,
    this.materials,
    this.log,
  });

  final CodexEntry entry;
  final Future<bool> Function(Uri url) onOpen;

  /// How many of each material the commander has, see [ownedMaterials].
  final Map<String, int>? materials;

  /// What the commander logged in the codex of the game, see [CodexLog].
  final CodexLog? log;

  @override
  Widget build(final BuildContext context) {
    final owned = materials ?? ownedMaterials();
    final body = switch (entry.kind) {
      CodexKind.ship => _ship(shipSpecOf(entry.name)!),
      CodexKind.module => _module(context, entry.name),
      CodexKind.engineer => _engineer(context, entry.name, owned),
      CodexKind.engineering => switch (blueprintOf(entry.id ?? '')) {
        final b? => _blueprint(context, b, owned),
        null => _experimental(context, experimentalOf(entry.id ?? '')!, owned),
      },
      CodexKind.onFootEngineering => _onFootRecipe(owned),
      CodexKind.techBroker => _techBroker(owned),
      CodexKind.material ||
      CodexKind.onFoot ||
      CodexKind.commodity => _origin(context, owned),
      CodexKind.codex => _codexEntry(context),
      _ => const <Widget>[],
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(entry.shown),
        actions: [
          IconButton(
            key: const ValueKey('codex-detail-wiki'),
            icon: const Icon(Icons.open_in_new),
            tooltip: tr('Latest on the wiki'),
            onPressed: () => onOpen(wikiLink(entry.name)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ...body,
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Text(
              [
                for (final (text, _) in _sources()) text,
                tr('The game may have changed since: the wiki has the latest.'),
              ].join(' '),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textDisabled),
            ),
          ),
          CodexSourceLinks(
            sources: [for (final (_, source) in _sources()) source, wikiSource],
            onOpen: onOpen,
          ),
        ],
      ),
    );
  }

  /// Where what the page shows comes from: a line for each, and its link.
  List<(String, CodexSource)> _sources() {
    final coriolis = tr(
      'Stats from coriolis-data by EDCD ({date}), game data of Frontier '
      'Developments plc.',
      {'date': coriolisAsOf},
    );
    final edEngineer = tr(
      'Engineering and places from EDEngineer by Max ({date}).',
      {'date': edEngineerAsOf},
    );
    final sources = switch (entry.kind) {
      CodexKind.onFootEngineering ||
      CodexKind.techBroker => [(edEngineer, edEngineerSource)],
      CodexKind.engineer ||
      CodexKind.material ||
      CodexKind.onFoot ||
      CodexKind.commodity => [
        (coriolis, coriolisSource),
        (edEngineer, edEngineerSource),
      ],
      CodexKind.codex => [
        (
          tr(
            'Entries of the codex from the Canonn Interstellar Research Group '
            '({date}); what you logged from your journal.',
            {'date': canonnAsOf},
          ),
          canonnSource,
        ),
      ],
      _ => [(coriolis, coriolisSource)],
    };
    // A German name of EDEngineer on a page of other data.
    if (entry.local == null &&
        entry.shown != entry.name &&
        !sources.any((s) => s.$2 == edEngineerSource)) {
      sources.add((
        tr('German names from EDEngineer by Max.'),
        edEngineerSource,
      ));
    }
    return sources;
  }

  // --- Ships

  List<Widget> _ship(final ShipSpec s) {
    String sizes(final Iterable<int> list) {
      final counts = <int, int>{};
      for (final n in list) {
        counts[n] = (counts[n] ?? 0) + 1;
      }
      final keys = counts.keys.toList()..sort((a, b) => b.compareTo(a));
      return keys.map((k) => '${counts[k]}× ${hardpointSize(k)}').join(', ');
    }

    return [
      EdnaPanel(
        key: const ValueKey('codex-ship-hull'),
        title: tr('Hull'),
        children: [
          _Row(tr('Manufacturer'), s.manufacturer),
          _Row(tr('Landing pad'), padSize(s.size)),
          _Row(tr('Price'), formatCredits(s.cost)),
          _Row(tr('Hull mass'), '${formatDecimal(s.hullMass)} t'),
          _Row(
            tr('Speed / boost'),
            '${formatDecimal(s.speed)} / ${formatDecimal(s.boost)} m/s',
          ),
          _Row(tr('Armour'), formatDecimal(s.armour)),
          _Row(tr('Shields'), '${formatDecimal(s.shields)} MJ'),
          _Row(tr('Hardness'), formatDecimal(s.hardness)),
          _Row(tr('Mass lock factor'), '${s.masslock}'),
          _Row(tr('Crew seats'), '${s.crew}'),
        ],
      ),
      EdnaPanel(
        key: const ValueKey('codex-ship-slots'),
        title: tr('Slots'),
        children: [
          _Row(tr('Hardpoints'), sizes(s.hardpoints)),
          _Row(tr('Utility mounts'), '${s.utility}'),
          for (final (i, name) in coreSlotNames().indexed)
            if (i < s.core.length) _Row(name, tr('Size {n}', {'n': s.core[i]})),
          _Row(
            tr('Optional internals'),
            [
              for (final (size, only) in s.internals)
                only == null ? '$size' : '$size (${restrictedSlotName(only)})',
            ].join(', '),
          ),
        ],
      ),
    ];
  }

  // --- Modules

  List<Widget> _module(final BuildContext context, final String name) {
    final variants = coriolisModules[name]!;
    final keys = <String>[];
    for (final v in variants) {
      for (final k in v.stats.keys) {
        if (!keys.contains(k)) keys.add(k);
      }
    }
    final mounts = variants.any((v) => v.mount != null);
    String head(final String key) {
      final (label, unit) = moduleStatLabel(key);
      return unit.isEmpty ? label : '$label ($unit)';
    }

    final style = Theme.of(context).textTheme.bodySmall;
    final headStyle = style?.copyWith(
      color: EdnaTheme.orange,
      fontWeight: FontWeight.bold,
    );
    Widget cell(final String text, {final bool header = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(text, style: header ? headStyle : style),
    );
    final (blueprints, experimentals) = engineeringFor(name);
    return [
      EdnaPanel(
        key: const ValueKey('codex-module-variants'),
        title: tr('Sizes and ratings'),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: EdnaTheme.rule,
                  width: EdnaTheme.line,
                ),
              ),
              children: [
                TableRow(
                  children: [
                    cell(tr('Size'), header: true),
                    cell(tr('Rating'), header: true),
                    if (mounts) cell(tr('Mount'), header: true),
                    for (final k in keys) cell(head(k), header: true),
                  ],
                ),
                for (final v in variants)
                  TableRow(
                    children: [
                      cell('${v.size}'),
                      cell(v.rating),
                      if (mounts)
                        cell(switch (v.mount) {
                          'Fixed' => tr('Fixed'),
                          'Gimballed' => tr('Gimballed'),
                          'Turreted' => tr('Turreted'),
                          _ => v.mount ?? '',
                        }),
                      for (final k in keys)
                        cell(switch (v.stats[k]) {
                          null => '',
                          final x when k == 'cost' => formatNumber(x.round()),
                          final x => formatDecimal(x),
                        }),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
      if (blueprints.isNotEmpty || experimentals.isNotEmpty)
        EdnaPanel(
          key: const ValueKey('codex-module-engineering'),
          title: tr('Engineering'),
          children: [
            for (final b in blueprints)
              _link(
                context,
                CodexEntry(CodexKind.engineering, b.name, '', b.id),
                tr('Blueprint'),
              ),
            for (final x in experimentals)
              _link(
                context,
                CodexEntry(CodexKind.engineering, x.name, '', x.id),
                tr('Experimental effect'),
              ),
          ],
        ),
    ];
  }

  // --- Engineers

  List<Widget> _engineer(
    final BuildContext context,
    final String name,
    final Map<String, int> owned,
  ) => [
    if (unlockOf(name) case final unlock?)
      EdnaPanel(
        key: const ValueKey('codex-engineer-unlock'),
        title: tr('To unlock, besides the invitation'),
        children: _materials(unlock, owned),
      ),
    if (offeredBy(name) case final offered when offered.isNotEmpty)
      EdnaPanel(
        key: const ValueKey('codex-engineer-blueprints'),
        title: tr('Blueprints'),
        children: [
          for (final (b, grade) in offered)
            _link(
              context,
              CodexEntry(CodexKind.engineering, b.name, '', b.id),
              tr('{modules}, up to grade {grade}', {
                'modules': b.modules.join(', '),
                'grade': grade,
              }),
            ),
        ],
      ),
    if (onFootOfferedBy(name) case final offered when offered.isNotEmpty)
      EdnaPanel(
        key: const ValueKey('codex-engineer-on-foot'),
        title: tr('On-foot modifications'),
        children: [
          for (final r in offered)
            _link(
              context,
              CodexEntry(
                CodexKind.onFootEngineering,
                r.name,
                '',
                '${r.type}:${r.name}',
              ),
              r.type == 'Suit' ? tr('Suit') : tr('Weapon'),
            ),
        ],
      ),
  ];

  // --- Engineering on foot, technology brokers

  List<Widget> _onFootRecipe(final Map<String, int> owned) {
    final [type, ...rest] = (entry.id ?? '').split(':');
    final recipes = onFootRecipes(type, rest.join(':'));
    return [
      for (final r in recipes)
        EdnaPanel(
          key: ValueKey('codex-on-foot-${r.grade ?? 0}'),
          title: r.grade == null
              ? tr('Modification')
              : tr('Upgrade to grade {n}', {'n': r.grade}),
          children: [
            if (r.engineers.isNotEmpty)
              _Row(tr('Engineers'), r.engineers.join(', '))
            else if (r.grade != null)
              _Row(tr('Where'), tr('Pioneer Supplies')),
            ..._materials(r.ingredients, owned),
            for (final (property, change, good) in r.effects)
              _Row(_german(property), change, color: _good(good)),
          ],
        ),
    ];
  }

  List<Widget> _techBroker(final Map<String, int> owned) {
    final r = techBrokerRecipe(entry.name);
    if (r == null) return const [];
    return [
      EdnaPanel(
        key: const ValueKey('codex-tech-broker'),
        title: techBrokerName(r.type),
        children: _materials(r.ingredients, owned),
      ),
    ];
  }

  // --- Materials, goods, commodities

  List<Widget> _origin(
    final BuildContext context,
    final Map<String, int> owned,
  ) {
    final o = originOf(entry.name);
    final uses = usesOf(entry.name);
    final have = owned[ownedKey(entry.name)];
    return [
      if (o != null)
        EdnaPanel(
          key: const ValueKey('codex-origin'),
          title: tr('Where to find'),
          children: [
            for (final place in o.origins) Text(_german(place)),
            if (o.buildings.isNotEmpty)
              _Row(tr('Buildings'), o.buildings.join(', ')),
            if (o.containers.isNotEmpty)
              _Row(tr('Containers'), o.containers.map(_german).join(', ')),
            if (o.value case final value?)
              _Row(tr('Sells for'), formatCredits(value)),
            if (have != null) _Row(tr('You have'), formatNumber(have)),
          ],
        ),
      if (uses.isNotEmpty)
        EdnaPanel(
          key: const ValueKey('codex-uses'),
          title: tr('Used for'),
          children: [
            for (final e in uses) _link(context, e, codexKindName(e.kind)),
          ],
        ),
    ];
  }

  // --- Entries of the codex of the game

  List<Widget> _codexEntry(final BuildContext context) {
    final id = entry.entryId;
    final ref = canonnCodex[id];
    final find = (log ?? SessionStorage().codexLog).finds[id];
    return [
      if (ref != null)
        EdnaPanel(
          key: const ValueKey('codex-entry-reference'),
          title: tr('Codex'),
          children: [
            if (ref.category.isNotEmpty && ref.category != 'None')
              _Row(tr('Category'), codexCategoryName(ref.category)),
            if (ref.kind.isNotEmpty) _Row(tr('Kind'), ref.kind),
            _Row(tr('Since'), ref.odyssey ? 'Odyssey' : 'Horizons'),
            if (ref.value case final value?)
              _Row(tr('Vista Genomics pays'), formatCredits(value)),
          ],
        ),
      EdnaPanel(
        key: const ValueKey('codex-entry-log'),
        title: tr('Your log'),
        children: [
          if (find == null)
            Text(
              tr('Not logged by you, as far as your journal tells.'),
              style: const TextStyle(color: EdnaTheme.textDisabled),
            )
          else ...[
            _Row(tr('First logged'), formatDate(find.first)),
            if (find.system.isNotEmpty) _Row(tr('In'), find.system),
            if (find.regions.isNotEmpty)
              _Row(tr('Regions'), find.regions.join(', ')),
            if (find.paid case final paid?)
              _Row(tr('Vista Genomics paid you'), formatCredits(paid)),
            if (find.systemAddress case final address?)
              Align(
                alignment: Alignment.centerRight,
                child: BookmarkButton(
                  key: const ValueKey('codex-entry-bookmark'),
                  targets: [
                    (
                      kind: BookmarkKind.codex,
                      label: [
                        find.name ?? entry.shown,
                        if (find.system.isNotEmpty) find.system,
                      ].join(' · '),
                      params: {
                        'systemAddress': address,
                        'systemName': find.system,
                        'detail': find.name ?? entry.shown,
                        'bodyId': ?find.bodyId,
                        'lat': ?find.latitude,
                        'lon': ?find.longitude,
                      },
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    ];
  }

  /// [english] in German where EDEngineer knows it and the player reads
  /// German.
  static String _german(final String english) =>
      TrLocale.language == 'de' ? edGerman[english] ?? english : english;

  // --- Engineering

  List<Widget> _blueprint(
    final BuildContext context,
    final Blueprint b,
    final Map<String, int> owned,
  ) => [
    _modules(context, b.modules),
    for (final g in b.grades)
      EdnaPanel(
        key: ValueKey('codex-grade-${g.grade}'),
        title: tr('Grade {n}', {'n': g.grade}),
        children: [
          if (g.engineers.isNotEmpty)
            _Row(tr('Engineers'), g.engineers.join(', ')),
          ..._materials(g.materials, owned),
          for (final MapEntry(key: k, value: e) in g.effects.entries)
            _Row(moduleStatLabel(k).$1, _effect(k, e), color: _good(e.good)),
        ],
      ),
  ];

  List<Widget> _experimental(
    final BuildContext context,
    final ExperimentalEffect x,
    final Map<String, int> owned,
  ) => [
    if (x.description.isNotEmpty) EdnaPanel(children: [Text(x.description)]),
    _modules(context, x.modules),
    EdnaPanel(title: tr('Materials'), children: _materials(x.materials, owned)),
  ];

  Widget _modules(final BuildContext context, final List<String> modules) =>
      EdnaPanel(
        title: tr('For'),
        children: [
          for (final m in modules)
            _link(context, CodexEntry(CodexKind.module, m), tr('Module')),
        ],
      );

  /// What a roll costs, and - while the journal tells - how many of each
  /// the commander has.
  List<Widget> _materials(
    final Map<String, int> needed,
    final Map<String, int> owned,
  ) => [
    for (final MapEntry(key: name, value: n) in needed.entries)
      _Row(
        _german(name),
        owned.isEmpty
            ? '×$n'
            : tr('×{n} (you have {have})', {
                'n': n,
                'have': owned[ownedKey(name)] ?? 0,
              }),
        color: owned.isEmpty
            ? null
            : (owned[ownedKey(name)] ?? 0) >= n
            ? EdnaTheme.ok
            : EdnaTheme.textDisabled,
      ),
  ];

  static String _effect(final String key, final BlueprintEffect e) {
    final (lo, hi, :percent, good: _) = e;
    final unit = percent ? ' %' : ' ${moduleStatLabel(key).$2}'.trimRight();
    String one(final double v) =>
        '${v > 0 ? '+' : ''}${formatDecimal(v, digits: percent ? 1 : 2)}'
        '${unit.isEmpty ? '' : unit}';
    return lo == hi
        ? one(lo)
        : tr('{from} to {to}', {'from': one(lo), 'to': one(hi)});
  }

  static Color? _good(final bool? good) => switch (good) {
    true => EdnaTheme.ok,
    false => EdnaTheme.danger,
    null => null,
  };

  Widget _link(
    final BuildContext context,
    final CodexEntry e,
    final String kind,
  ) => ListTile(
    key: ValueKey('codex-link-${e.id ?? e.name}'),
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(e.shown),
    subtitle: Text(kind),
    trailing: Icon(
      e.hasDetails ? Icons.chevron_right : Icons.open_in_new,
      size: 18,
      color: EdnaTheme.label,
    ),
    onTap: () => openCodexEntry(
      context,
      e,
      onOpen: onOpen,
      materials: materials,
      log: log,
    ),
  );
}

/// The links to where the codex has what it shows from, see [CodexSource].
class CodexSourceLinks extends StatelessWidget {
  const CodexSourceLinks({
    super.key,
    required this.sources,
    this.onOpen = openLink,
  });

  final List<CodexSource> sources;
  final Future<bool> Function(Uri url) onOpen;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      children: [
        for (final s in sources)
          TextButton.icon(
            key: ValueKey('codex-source-${s.name}'),
            icon: const Icon(Icons.open_in_new, size: 14),
            label: Text(s.name),
            onPressed: () => onOpen(Uri.parse(s.url)),
          ),
      ],
    ),
  );
}

/// 1 to 4 as small to huge.
String hardpointSize(final int size) => switch (size) {
  1 => tr('Small'),
  2 => tr('Medium'),
  3 => tr('Large'),
  4 => tr('Huge'),
  _ => '$size',
};

String padSize(final int size) => switch (size) {
  1 => tr('Small'),
  2 => tr('Medium'),
  3 => tr('Large'),
  _ => '$size',
};

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(color: EdnaTheme.textMediumEmphasis),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(value, style: TextStyle(color: color)),
        ),
      ],
    ),
  );
}
