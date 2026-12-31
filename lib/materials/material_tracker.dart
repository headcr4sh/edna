import 'package:edna/materials/material_catalogue.dart';
import 'package:edna/player_state/state_table.dart';

/// A stack of one material.
class MaterialStack {
  const MaterialStack({
    required this.name,
    required this.category,
    required this.count,
    this.localised,
  });

  /// The journal name, lower case.
  final String name;
  final MaterialCategory category;
  final int count;

  /// The name the journal gave the material, if it did.
  final String? localised;

  MaterialInfo? get info => materialCatalogue[name];

  /// 1 to 5, `null` if the catalogue does not know the material.
  int? get grade => info?.grade;
  int? get cap => materialCap(grade);

  /// The English name to show.
  String get title => info?.english ?? localised ?? name;

  Map<String, Object?> toJson() => {
    'n': name,
    'c': category.index,
    'k': count,
    'l': ?localised,
  };

  static MaterialStack? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['n'] is! String ||
        json['c'] is! int ||
        json['k'] is! int ||
        (json['c'] as int) < 0 ||
        (json['c'] as int) >= MaterialCategory.values.length) {
      return null;
    }
    return MaterialStack(
      name: json['n'] as String,
      category: MaterialCategory.values[json['c'] as int],
      count: json['k'] as int,
      localised: json['l'] is String ? json['l'] as String : null,
    );
  }
}

/// The materials of the ship, folded from the journal: `Materials` at login
/// tells all of them, collecting, discarding, trading, crafting, synthesis,
/// technology broker, mission rewards, research and engineer contributions
/// change them.
class MaterialTracker {
  static const tables = [
    StateTable('commander_material', {
      'c': 'category INTEGER',
      'n': 'name TEXT',
      'k': 'count INTEGER',
      'l': 'localised TEXT',
    }, index: 'position'),
  ];

  static const events = {
    'Materials',
    'MaterialCollected',
    'MaterialDiscarded',
    'MaterialTrade',
    'EngineerCraft',
    'Synthesis',
    'TechnologyBroker',
    'MissionCompleted',
    'ScientificResearch',
    'EngineerContribution',
  };

  final Map<String, MaterialStack> _stacks = {};

  /// Goes on from what [toJson] told.
  void restore(final Object? json) {
    _stacks.clear();
    for (final s in listFromJson(json)) {
      _stacks[_key(s.category, s.name)] = s;
    }
  }

  static String _key(final MaterialCategory c, final String n) =>
      '${c.index}:$n';

  bool get isEmpty => _stacks.isEmpty;

  /// All materials, those of a category first by grade (highest first, unknown
  /// last), then by name.
  List<MaterialStack> get stacks {
    final list = _stacks.values.toList()
      ..sort((a, b) {
        final c = a.category.index.compareTo(b.category.index);
        if (c != 0) return c;
        final g = (b.grade ?? 0).compareTo(a.grade ?? 0);
        return g != 0 ? g : a.title.compareTo(b.title);
      });
    return list;
  }

  List<MaterialStack> of(final MaterialCategory category) => [
    for (final s in stacks)
      if (s.category == category) s,
  ];

  void clear() => _stacks.clear();

  /// How many of the material [name] the ship holds.
  int count(final String name) => [
    for (final s in _stacks.values)
      if (s.name == name.toLowerCase()) s.count,
  ].fold(0, (a, b) => a + b);

  /// Changes the stack by [delta]; the category [hint] is used if the
  /// material is not known, else the catalogue or the stacks tell.
  bool _change(
    final Object? rawName,
    final int delta, {
    final Object? category,
    final Object? localised,
  }) {
    if (rawName is! String || rawName.isEmpty || delta == 0) return false;
    final name = rawName.toLowerCase();
    var cat = MaterialCategory.fromJournal(category);
    cat ??= materialCatalogue[name]?.category;
    cat ??= _stacks.values
        .where((final s) => s.name == name)
        .map((final s) => s.category)
        .firstOrNull;
    // Without a category the material cannot be told apart from others.
    if (cat == null) return false;
    final key = _key(cat, name);
    final old = _stacks[key];
    final count = (old?.count ?? 0) + delta;
    if (count <= 0) return _stacks.remove(key) != null;
    _stacks[key] = MaterialStack(
      name: name,
      category: cat,
      count: count,
      localised:
          (localised is String && localised.isNotEmpty ? localised : null) ??
          old?.localised,
    );
    return true;
  }

  static int? _int(final Object? v) => v is num ? v.toInt() : null;

  /// A list of `{Name, Count, ...}` objects, or a map of name to count.
  Iterable<(Object?, int, Map<dynamic, dynamic>?)> _items(
    final Object? v,
  ) sync* {
    if (v is List) {
      for (final i in v) {
        if (i is Map && _int(i['Count']) != null) {
          yield (i['Name'], _int(i['Count'])!, i);
        }
      }
    } else if (v is Map) {
      for (final e in v.entries) {
        if (_int(e.value) != null) yield (e.key, _int(e.value)!, null);
      }
    }
  }

  /// Takes the journal event [json] into account, returns whether the
  /// materials changed.
  bool apply(final Map<String, dynamic> json) {
    var changed = false;
    void change(
      final Object? name,
      final int delta, {
      final Object? category,
      final Object? localised,
    }) {
      changed |= _change(name, delta, category: category, localised: localised);
    }

    switch (json['event']) {
      case 'Materials':
        final before = _signature();
        _stacks.clear();
        for (final cat in MaterialCategory.values) {
          for (final (name, count, item) in _items(json[cat.journalName])) {
            change(
              name,
              count,
              category: cat.journalName,
              localised: item?['Name_Localised'],
            );
          }
        }
        return before != _signature();
      case 'MaterialCollected':
        change(
          json['Name'],
          _int(json['Count']) ?? 0,
          category: json['Category'],
          localised: json['Name_Localised'],
        );
      case 'MaterialDiscarded':
        change(
          json['Name'],
          -(_int(json['Count']) ?? 0),
          category: json['Category'],
          localised: json['Name_Localised'],
        );
      case 'MaterialTrade':
        final paid = json['Paid'];
        final received = json['Received'];
        if (paid is Map && received is Map) {
          change(
            paid['Material'],
            -(_int(paid['Quantity']) ?? 0),
            category: paid['Category'],
          );
          change(
            received['Material'],
            _int(received['Quantity']) ?? 0,
            category: received['Category'],
            localised: received['Material_Localised'],
          );
        }
      case 'EngineerCraft':
        for (final (name, count, _) in _items(json['Ingredients'])) {
          change(name, -count);
        }
      case 'Synthesis':
        for (final (name, count, _) in _items(json['Materials'])) {
          change(name, -count);
        }
      case 'TechnologyBroker':
        for (final (name, count, item) in _items(json['Materials'])) {
          change(name, -count, category: item?['Category']);
        }
      case 'MissionCompleted':
        for (final (name, count, item) in _items(json['MaterialsReward'])) {
          change(
            name,
            count,
            category: item?['Category'],
            localised: item?['Name_Localised'],
          );
        }
      case 'ScientificResearch':
        change(
          json['Name'],
          -(_int(json['Count']) ?? 0),
          category: json['Category'],
        );
      case 'EngineerContribution':
        if (json['Type'] == 'Material') {
          change(
            json['Material'],
            -(_int(json['Quantity']) ?? 0),
            category: json['Category'],
          );
        }
    }
    return changed;
  }

  String _signature() => [
    for (final s in stacks) '${s.category.index}:${s.name}=${s.count}',
  ].join(',');

  List<Object?> toJson() => [for (final s in stacks) s.toJson()];

  static List<MaterialStack> listFromJson(final Object? json) => [
    if (json is List)
      for (final j in json) ?MaterialStack.tryFromJson(j),
  ];
}
