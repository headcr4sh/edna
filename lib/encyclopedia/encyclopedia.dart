import 'package:edna/encyclopedia/commodity_catalogue.dart';
import 'package:edna/encyclopedia/coriolis.dart';
import 'package:edna/encyclopedia/coriolis_catalogue.dart';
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

enum EncyclopediaKind {
  ship,
  module,
  engineering,
  material,
  commodity,

  /// What no list holds, see [EncyclopediaEntry.other].
  other;

  /// The kinds the lists hold.
  static const listed = [ship, module, engineering, material, commodity];
}

String encyclopediaKindName(final EncyclopediaKind kind) => switch (kind) {
  EncyclopediaKind.ship => tr('Ships'),
  EncyclopediaKind.module => tr('Modules'),
  EncyclopediaKind.engineering => tr('Engineering'),
  EncyclopediaKind.material => tr('Materials'),
  EncyclopediaKind.commodity => tr('Commodities'),
  EncyclopediaKind.other => '',
};

/// One thing of the game the wiki has an article on, or should have.
final class EncyclopediaEntry {
  const EncyclopediaEntry(this.kind, this.name, [this.detail = '', this.id]);

  /// Something no list of E.D.N.A. holds, e.g. a star system: only the
  /// wiki may know it.
  const EncyclopediaEntry.other(this.name)
    : kind = EncyclopediaKind.other,
      detail = '',
      id = null;

  final EncyclopediaKind kind;

  /// The English name, as the wiki names its articles.
  final String name;
  final String detail;

  /// Where names are not unique: the journal name of a blueprint or an
  /// experimental effect.
  final String? id;

  /// Whether E.D.N.A. has stats of it to show, see [shipSpecOf] ...
  bool get hasDetails => switch (kind) {
    EncyclopediaKind.ship => shipSpecOf(name) != null,
    EncyclopediaKind.module => coriolisModules.containsKey(name),
    EncyclopediaKind.engineering => true,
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

String _listed(final List<String> names) => names.length <= 2
    ? names.join(', ')
    : tr('{names} and {count} more', {
        'names': names.take(2).join(', '),
        'count': names.length - 2,
      });

/// Everything the tables of EDCD's FDevIDs name - ships, modules, materials
/// and commodities - and the engineering of coriolis-data, by kind and name.
List<EncyclopediaEntry> encyclopediaEntries() {
  final entries = <EncyclopediaEntry>[
    for (final name in shipTypeNames)
      EncyclopediaEntry(EncyclopediaKind.ship, name),
    ..._modules(),
    for (final b in coriolisBlueprints)
      EncyclopediaEntry(
        EncyclopediaKind.engineering,
        b.name,
        tr('Blueprint for {modules}', {'modules': _listed(b.modules)}),
        b.id,
      ),
    for (final x in coriolisExperimentals)
      EncyclopediaEntry(
        EncyclopediaKind.engineering,
        x.name,
        tr('Experimental effect for {modules}', {
          'modules': _listed(x.modules),
        }),
        x.id,
      ),
    for (final m in materialCatalogue.values)
      EncyclopediaEntry(
        EncyclopediaKind.material,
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
      EncyclopediaEntry(
        EncyclopediaKind.commodity,
        name,
        rare ? tr('{category}, rare', {'category': category}) : category,
      ),
  ];
  final seen = <(EncyclopediaKind, String)>{};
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
Iterable<EncyclopediaEntry> _modules() {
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
    (final name) => EncyclopediaEntry(
      EncyclopediaKind.module,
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
Iterable<EncyclopediaEntry> searchEncyclopedia(
  final List<EncyclopediaEntry> entries,
  final String query, {
  final Set<EncyclopediaKind> kinds = const {},
}) {
  final q = query.trim().toLowerCase();
  return entries.where(
    (final e) =>
        (kinds.isEmpty || kinds.contains(e.kind)) &&
        (q.isEmpty || e.name.toLowerCase().contains(q)),
  );
}
