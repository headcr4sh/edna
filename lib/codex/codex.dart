import 'package:edna/codex/fdev_catalogue.dart';
import 'package:edna/codex/coriolis.dart';
import 'package:edna/codex/coriolis_catalogue.dart';
import 'package:edna/frontier/capi_model.dart' show shipTypeName, shipTypeNames;
import 'package:edna/l10n/tr.dart';
import 'package:edna/materials/material_catalogue.dart';
import 'package:edna/ship/module_catalogue.dart';

/// The Elite Dangerous Wiki on Fandom, written by players. Its terms forbid
/// automated access: E.D.N.A. never fetches from it, it only opens its pages
/// in the browser of the player. See doc/fandom-wiki.md.
const wikiHome = 'https://elite-dangerous.fandom.com/wiki/Elite_Dangerous_Wiki';

/// The article of the wiki named [term], or - if there is none of that name -
/// what its search finds for it.
Uri wikiLink(final String term) => term.trim().isEmpty
    ? Uri.parse(wikiHome)
    : Uri.https('elite-dangerous.fandom.com', '/index.php', {
        'search': term.trim(),
        'title': 'Special:Search',
        'go': 'Go',
      });

enum CodexKind {
  ship,
  module,
  engineering,
  engineer,
  material,
  onFoot,
  commodity,
  rank,

  /// What no list holds, see [CodexEntry.other].
  other;

  /// The kinds the lists hold.
  static const listed = [
    ship,
    module,
    engineering,
    engineer,
    material,
    onFoot,
    commodity,
    rank,
  ];
}

String codexKindName(final CodexKind kind) => switch (kind) {
  CodexKind.ship => tr('Ships'),
  CodexKind.module => tr('Modules'),
  CodexKind.engineering => tr('Engineering'),
  CodexKind.engineer => tr('Engineers'),
  CodexKind.material => tr('Materials'),
  CodexKind.onFoot => tr('On foot'),
  CodexKind.commodity => tr('Commodities'),
  CodexKind.rank => tr('Ranks'),
  CodexKind.other => '',
};

/// One thing of the game the wiki has an article on, or should have.
final class CodexEntry {
  const CodexEntry(this.kind, this.name, [this.detail = '', this.id]);

  /// Something no list of E.D.N.A. holds, e.g. a star system: only the
  /// wiki may know it.
  const CodexEntry.other(this.name)
    : kind = CodexKind.other,
      detail = '',
      id = null;

  final CodexKind kind;

  /// The English name, as the wiki names its articles.
  final String name;
  final String detail;

  /// Where names are not unique: the journal name of a blueprint or an
  /// experimental effect, the ladder and name of a rank.
  final String? id;

  /// Whether E.D.N.A. has stats of it to show, see [shipSpecOf] ...
  bool get hasDetails => switch (kind) {
    CodexKind.ship => shipSpecOf(name) != null,
    CodexKind.module => coriolisModules.containsKey(name),
    CodexKind.engineering => true,
    CodexKind.engineer => offeredBy(name).isNotEmpty,
    _ => false,
  };
}

final Map<String, ShipSpec> _shipsByName = {
  for (final e in coriolisShips.entries) e.key.toLowerCase(): e.value,
};

/// The stats of the ship type [name] (as [shipTypeName] gives it).
ShipSpec? shipSpecOf(final String name) => _shipsByName[name.toLowerCase()];

final Map<String, Blueprint> _blueprints = {
  for (final b in coriolisBlueprints) b.id: b,
};
final Map<String, ExperimentalEffect> _experimentals = {
  for (final x in coriolisExperimentals) x.id: x,
};

Blueprint? blueprintOf(final String id) => _blueprints[id];
ExperimentalEffect? experimentalOf(final String id) => _experimentals[id];

/// The blueprints and experimental effects for the module [name].
(List<Blueprint>, List<ExperimentalEffect>) engineeringFor(final String name) =>
    (
      [
        for (final b in coriolisBlueprints)
          if (b.modules.contains(name)) b,
      ],
      [
        for (final x in coriolisExperimentals)
          if (x.modules.contains(name)) x,
      ],
    );

/// The blueprints [engineer] offers, and the highest grade of each.
List<(Blueprint, int)> offeredBy(final String engineer) => [
  for (final b in coriolisBlueprints)
    if (b.grades.where((g) => g.engineers.contains(engineer)) case final gs
        when gs.isNotEmpty)
      (b, gs.map((g) => g.grade).reduce((a, b) => a > b ? a : b)),
];

/// A rank ladder of FDevIDs, as players know it.
String rankLadderName(final String ladder) => switch (ladder) {
  'Combat' => tr('Combat'),
  'Trade' => tr('Trade'),
  'Exploration' => tr('Exploration'),
  'CQC' => tr('CQC'),
  'Federation' => tr('Federation'),
  'Empire' => tr('Empire'),
  _ => ladder,
};

/// A category of what commanders carry on foot.
String onFootCategoryName(final String category) => switch (category) {
  'Component' => tr('Component'),
  'Consumable' => tr('Consumable'),
  'Data' => tr('Data'),
  'Item' => tr('Goods'),
  _ => category,
};

String _listed(final List<String> names) => names.length <= 2
    ? names.join(', ')
    : tr('{names} and {count} more', {
        'names': names.take(2).join(', '),
        'count': names.length - 2,
      });

/// Everything the tables of EDCD's FDevIDs name - ships, modules, engineers,
/// materials, what is carried on foot, commodities and ranks - and the
/// engineering of coriolis-data, by kind and name.
List<CodexEntry> codexEntries() {
  final entries = <CodexEntry>[
    for (final name in shipTypeNames) CodexEntry(CodexKind.ship, name),
    ..._modules(),
    for (final b in coriolisBlueprints)
      CodexEntry(
        CodexKind.engineering,
        b.name,
        tr('Blueprint for {modules}', {'modules': _listed(b.modules)}),
        b.id,
      ),
    for (final x in coriolisExperimentals)
      CodexEntry(
        CodexKind.engineering,
        x.name,
        tr('Experimental effect for {modules}', {
          'modules': _listed(x.modules),
        }),
        x.id,
      ),
    for (final name in fdevEngineers)
      CodexEntry(CodexKind.engineer, name, switch (offeredBy(name).length) {
        0 => '',
        final n => tr('{n} ship blueprints', {'n': n}),
      }),
    for (final (category, name) in fdevOnFoot)
      CodexEntry(CodexKind.onFoot, name, onFootCategoryName(category)),
    for (final MapEntry(key: ladder, value: ranks) in fdevRanks.entries)
      for (final (i, rank) in ranks.indexed)
        if (rank != 'None')
          CodexEntry(
            CodexKind.rank,
            rank,
            tr('{ladder} rank {n} of {count}', {
              'ladder': rankLadderName(ladder),
              'n': i,
              'count': ranks.length - 1,
            }),
            '$ladder:$rank',
          ),
    for (final m in materialCatalogue.values)
      CodexEntry(
        CodexKind.material,
        m.english,
        tr('{category}, grade {grade}', {
          'category': switch (m.category) {
            MaterialCategory.raw => tr('Raw'),
            MaterialCategory.manufactured => tr('Manufactured'),
            MaterialCategory.encoded => tr('Encoded'),
          },
          'grade': m.grade,
        }),
      ),
    for (final (category, name, :rare) in fdevCommodities)
      CodexEntry(
        CodexKind.commodity,
        name,
        rare ? tr('{category}, rare', {'category': category}) : category,
      ),
  ];
  final seen = <(CodexKind, String)>{};
  entries.retainWhere((final e) => seen.add((e.kind, e.id ?? e.name)));
  entries.sort((final a, final b) {
    final byKind = a.kind.index.compareTo(b.kind.index);
    return byKind != 0
        ? byKind
        : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return entries;
}

/// The modules by name, with the sizes and ratings they come in.
Iterable<CodexEntry> _modules() {
  final sizes = <String, Set<int>>{};
  final ratings = <String, Set<String>>{};
  for (final (size, rating, name, _) in fdevModules.values) {
    final known = sizes[name] ??= {};
    if (size > 0) known.add(size);
    if (rating.isNotEmpty) (ratings[name] ??= {}).add(rating);
  }
  String span<T extends Comparable<T>>(final Iterable<T> values) {
    final sorted = values.toList()..sort();
    return sorted.length == 1
        ? '${sorted.first}'
        : '${sorted.first}–${sorted.last}';
  }

  return sizes.keys.map(
    (final name) => CodexEntry(
      CodexKind.module,
      name,
      [
        if (sizes[name]!.isNotEmpty)
          tr('Size {sizes}', {'sizes': span(sizes[name]!)}),
        if (ratings[name] case final r?) span(r),
      ].join(' · '),
    ),
  );
}

/// The entries of [kinds] whose name contains [query], any case.
Iterable<CodexEntry> searchCodex(
  final List<CodexEntry> entries,
  final String query, {
  final Set<CodexKind> kinds = const {},
}) {
  final q = query.trim().toLowerCase();
  return entries.where(
    (final e) =>
        (kinds.isEmpty || kinds.contains(e.kind)) &&
        (q.isEmpty || e.name.toLowerCase().contains(q)),
  );
}
