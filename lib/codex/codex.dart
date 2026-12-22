import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/codex/codex_log.dart';
import 'package:edna/codex/edengineer_catalogue.dart';
import 'package:edna/codex/fdev_catalogue.dart';
import 'package:edna/codex/coriolis.dart';
import 'package:edna/codex/coriolis_catalogue.dart';
import 'package:edna/frontier/capi_model.dart' show shipTypeName, shipTypeNames;
import 'package:edna/l10n/tr.dart';
import 'package:edna/materials/material_catalogue.dart';
import 'package:edna/powerplay/powers.dart';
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

/// Where the codex has what it shows from, linked wherever it is shown.
typedef CodexSource = ({String name, String url});

const CodexSource fdevIdsSource = (
  name: 'EDCD FDevIDs',
  url: 'https://github.com/EDCD/FDevIDs',
);
const CodexSource coriolisSource = (
  name: 'EDCD coriolis-data',
  url: 'https://github.com/EDCD/coriolis-data',
);
const CodexSource edEngineerSource = (
  name: 'EDEngineer',
  url: 'https://github.com/msarilar/EDEngineer',
);
const CodexSource canonnSource = (
  name: 'Canonn Interstellar Research Group',
  url: 'https://canonn.science',
);
const CodexSource wikiSource = (name: 'Elite Dangerous Wiki', url: wikiHome);

enum CodexKind {
  ship,
  module,
  engineering,
  onFootEngineering,
  techBroker,
  engineer,
  material,
  onFoot,
  commodity,

  /// The entries of the codex of the game: biology, geology, anomalies ...
  codex,
  galaxy,
  rank,

  /// The powers of Powerplay, see [powers].
  power,

  /// What no list holds, see [CodexEntry.other].
  other,
}

String codexKindName(final CodexKind kind) => switch (kind) {
  CodexKind.ship => tr('Ships'),
  CodexKind.module => tr('Modules'),
  CodexKind.engineering => tr('Engineering'),
  CodexKind.onFootEngineering => tr('On-foot engineering'),
  CodexKind.techBroker => tr('Technology brokers'),
  CodexKind.engineer => tr('Engineers'),
  CodexKind.material => tr('Materials'),
  CodexKind.onFoot => tr('On foot'),
  CodexKind.commodity => tr('Commodities'),
  CodexKind.codex => tr('Codex entries'),
  CodexKind.galaxy => tr('Galaxy'),
  CodexKind.rank => tr('Ranks'),
  CodexKind.power => tr('Powers'),
  CodexKind.other => '',
};

/// One thing of the game the wiki has an article on, or should have.
final class CodexEntry {
  const CodexEntry(this.kind, this.name, [this.detail = '', this.id])
    : local = null;

  /// Something no list of E.D.N.A. holds, e.g. a star system: only the
  /// wiki may know it.
  const CodexEntry.other(this.name)
    : kind = CodexKind.other,
      detail = '',
      id = null,
      local = null;

  /// An entry of the codex of the game, [local] its name in the language
  /// of the game where the commander logged it.
  const CodexEntry.codex(this.name, this.detail, final int entryId, this.local)
    : kind = CodexKind.codex,
      id = '$entryId';

  final CodexKind kind;

  /// The English name, as the wiki names its articles.
  final String name;
  final String detail;

  /// Where names are not unique: the journal name of a blueprint or an
  /// experimental effect, the ladder and name of a rank, the type and name of
  /// an on-foot recipe, the group and name of a term of the galaxy, the
  /// entry ID of a codex entry.
  final String? id;

  /// The name in the language of the game, see [CodexEntry.codex].
  final String? local;

  /// The name shown: the one of the game where the player does not read
  /// English, the German one of EDEngineer, or else [name].
  String get shown => switch (TrLocale.language) {
    'en' => name,
    'de' => local ?? edGerman[name] ?? name,
    _ => local ?? name,
  };

  /// Whether E.D.N.A. has details of it to show, see [shipSpecOf] ...
  bool get hasDetails => switch (kind) {
    CodexKind.ship => shipSpecOf(name) != null,
    CodexKind.module => coriolisModules.containsKey(name),
    CodexKind.engineering ||
    CodexKind.onFootEngineering ||
    CodexKind.techBroker ||
    CodexKind.codex => true,
    CodexKind.engineer =>
      offeredBy(name).isNotEmpty ||
          onFootOfferedBy(name).isNotEmpty ||
          unlockOf(name) != null,
    CodexKind.material ||
    CodexKind.onFoot ||
    CodexKind.commodity => originOf(name) != null || usesOf(name).isNotEmpty,
    _ => false,
  };

  /// The entry ID of a codex entry.
  int? get entryId => kind == CodexKind.codex ? int.tryParse(id ?? '') : null;
}

final Map<String, ShipSpec> _shipsByName = {
  for (final e in coriolisShips.entries) e.key.toLowerCase(): e.value,
};

/// The stats of the ship type [name] (as [shipTypeName] gives it).
ShipSpec? shipSpecOf(final String name) => _shipsByName[name.toLowerCase()];

/// The landing pad the ship type [type] (the journal's symbol) needs: 1
/// small, 2 medium, 3 large; `null` if unknown.
int? landingPadOf(final String? type) =>
    type == null ? null : shipSpecOf(shipTypeName(type))?.size;

final Map<String, String> _commodityNames = {
  for (final (_, name, rare: _, :symbol) in fdevCommodities) symbol: name,
  'liquidoxygen': 'Liquid Oxygen',
};

/// The English name of the commodity [symbol] (`commoditySymbol`), e.g.
/// `Microbial Furnaces` for `heliostaticfurnaces`.
String? commodityNameOf(final String symbol) =>
    _commodityNames[symbol.toLowerCase()];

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

/// The recipes of the on-foot engineering named [name] for [type] (`Suit`,
/// `Weapon`): one, or the upgrades of each grade.
List<EdRecipe> onFootRecipes(final String type, final String name) => [
  for (final r in edOnFoot)
    if (r.type == type && r.name == name) r,
];

/// The modifications of suits and weapons [engineer] offers.
List<EdRecipe> onFootOfferedBy(final String engineer) => [
  for (final r in edOnFoot)
    if (r.engineers.contains(engineer)) r,
];

/// What the technology brokers want for [name].
EdRecipe? techBrokerRecipe(final String name) =>
    edTechBroker.where((r) => r.name == name).firstOrNull;

final Map<String, Map<String, int>> _unlocks = {
  for (final e in edUnlocks.entries) e.key.toLowerCase(): e.value,
};

/// The materials [engineer] wants to be unlocked, if EDEngineer knows them.
Map<String, int>? unlockOf(final String engineer) =>
    _unlocks[engineer.toLowerCase()];

final Map<String, EdOrigin> _origins = {
  for (final e in edOrigins.entries) e.key.toLowerCase(): e.value,
};

/// Where [name] - a material, a good carried on foot, a commodity - is found.
EdOrigin? originOf(final String name) => _origins[name.toLowerCase()];

/// What needs each thing by name, lower case, see [usesOf].
final Map<String, List<CodexEntry>> _uses = () {
  final uses = <String, List<CodexEntry>>{};
  void add(final Iterable<String> names, final CodexEntry entry) {
    for (final n in names) {
      final list = uses.putIfAbsent(n.toLowerCase(), () => []);
      if (!list.any((e) => e.kind == entry.kind && e.id == entry.id)) {
        list.add(entry);
      }
    }
  }

  for (final b in coriolisBlueprints) {
    add({
      for (final g in b.grades) ...g.materials.keys,
    }, CodexEntry(CodexKind.engineering, b.name, '', b.id));
  }
  for (final x in coriolisExperimentals) {
    add(x.materials.keys, CodexEntry(CodexKind.engineering, x.name, '', x.id));
  }
  for (final r in edOnFoot) {
    add(r.ingredients.keys, _onFootEntry(r));
  }
  for (final r in edTechBroker) {
    add(r.ingredients.keys, _techBrokerEntry(r));
  }
  return uses;
}();

/// The recipes - blueprints, experimental effects, on-foot engineering,
/// technology broker unlocks - which need [name].
List<CodexEntry> usesOf(final String name) =>
    _uses[name.toLowerCase()] ?? const [];

CodexEntry _onFootEntry(final EdRecipe r) =>
    CodexEntry(CodexKind.onFootEngineering, r.name, switch (r.type) {
      'Suit' => r.grade == null ? tr('Suit modification') : tr('Suit upgrade'),
      _ => r.grade == null ? tr('Weapon modification') : tr('Weapon upgrade'),
    }, '${r.type}:${r.name}');

CodexEntry _techBrokerEntry(final EdRecipe r) =>
    CodexEntry(CodexKind.techBroker, r.name, techBrokerName(r.type), r.name);

/// A technology broker by the kind of technology it sells.
String techBrokerName(final String type) => switch (type) {
  'Guardian' => tr('Guardian technology broker'),
  _ => tr('Human technology broker'),
};

/// A group of the terms of the galaxy.
String galaxyGroupName(final String group) => switch (group) {
  'Economy' => tr('Economy'),
  'Government' => tr('Government'),
  'Security' => tr('Security'),
  'Allegiance' => tr('Allegiance'),
  'Faction state' => tr('Faction state'),
  'Happiness' => tr('Happiness'),
  'Passenger' => tr('Passenger'),
  'Ring' => tr('Ring'),
  'Terraforming' => tr('Terraforming'),
  _ => group,
};

/// A category of the codex of the game, as Canonn names it.
String codexCategoryName(final String category) => switch (category) {
  'Biology' => tr('Biology'),
  'Geology' => tr('Geology'),
  'Anomaly' => tr('Anomaly'),
  'Cloud' => tr('Cloud'),
  'Thargoid' => tr('Thargoid'),
  'Guardian' => tr('Guardian'),
  'Tourist' => tr('Tourist'),
  _ => category,
};

/// The entries of the codex of the game Canonn knows, and those [log]
/// holds which it does not.
Iterable<CodexEntry> _codexOfGame(final CodexLog log) sync* {
  for (final MapEntry(key: id, value: c) in canonnCodex.entries) {
    final find = log.finds[id];
    yield CodexEntry.codex(
      c.name,
      [
        if (c.category.isNotEmpty && c.category != 'None')
          codexCategoryName(c.category),
        if (c.kind.isNotEmpty && c.kind != c.category) c.kind,
        if (find != null) tr('logged'),
      ].join(', '),
      id,
      find?.name,
    );
  }
  for (final find in log.finds.values) {
    if (canonnCodex.containsKey(find.id)) continue;
    final name = find.name ?? '#${find.id}';
    yield CodexEntry.codex(name, tr('logged'), find.id, null);
  }
}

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
/// materials, what is carried on foot, commodities, the terms of the galaxy
/// and ranks - the engineering of coriolis-data and of EDEngineer,
/// the entries of the codex of the game Canonn knows or the commander
/// logged ([log]) and the powers of Powerplay, by kind and name.
List<CodexEntry> codexEntries({final CodexLog log = const CodexLog()}) {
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
    for (final r in edOnFoot) _onFootEntry(r),
    for (final r in edTechBroker) _techBrokerEntry(r),
    for (final name in fdevEngineers)
      CodexEntry(
        CodexKind.engineer,
        name,
        [
          if (offeredBy(name).length case final n when n > 0)
            tr('{n} ship blueprints', {'n': n}),
          if (onFootOfferedBy(name).length case final n when n > 0)
            tr('{n} on-foot modifications', {'n': n}),
        ].join(', '),
      ),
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
    for (final (category, name, :rare, symbol: _) in fdevCommodities)
      CodexEntry(
        CodexKind.commodity,
        name,
        rare ? tr('{category}, rare', {'category': category}) : category,
      ),
    ..._codexOfGame(log),
    for (final name in powers) CodexEntry(CodexKind.power, name, tr('Power')),
    for (final name in formerPowers)
      CodexEntry(CodexKind.power, name, tr('Former power')),
    for (final (group, name) in fdevGalaxy)
      CodexEntry(
        CodexKind.galaxy,
        name,
        galaxyGroupName(group),
        '$group:$name',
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

/// The entries whose name - English or shown - contains [query], any case.
Iterable<CodexEntry> searchCodex(
  final List<CodexEntry> entries,
  final String query,
) {
  final q = query.trim().toLowerCase();
  return entries.where(
    (final e) =>
        q.isEmpty ||
        e.name.toLowerCase().contains(q) ||
        e.shown.toLowerCase().contains(q),
  );
}
