import 'package:edna/player_state/state_table.dart';

/// The kinds of items of the ship locker and the backpack.
enum LockerCategory {
  items,
  components,
  consumables,
  data;

  /// The key in `ShipLocker.json` and `Backpack.json`.
  String get fileKey => switch (this) {
    items => 'Items',
    components => 'Components',
    consumables => 'Consumables',
    data => 'Data',
  };

  /// The category a journal `Type` or `Category` names (`Item`, `Component`,
  /// `Consumable`, `Data`).
  static LockerCategory? fromJournal(final Object? value) {
    if (value is! String) return null;
    final v = value.toLowerCase();
    if (v.startsWith('item')) return items;
    if (v.startsWith('component')) return components;
    if (v.startsWith('consumable')) return consumables;
    if (v.startsWith('data')) return data;
    return null;
  }
}

/// A stack of one item.
class LockerStack {
  const LockerStack({
    required this.category,
    required this.name,
    required this.count,
    this.localised,
  });

  final LockerCategory category;

  /// The journal name, lower case.
  final String name;
  final int count;
  final String? localised;

  /// The name to show: the one of the game, else the journal name made
  /// readable.
  String get title {
    if (localised != null && localised!.isNotEmpty) return localised!;
    final words = name.replaceAll('_', ' ').trim();
    return words.isEmpty ? name : words[0].toUpperCase() + words.substring(1);
  }

  Map<String, Object?> toJson() => {
    'c': category.index,
    'n': name,
    'k': count,
    'l': ?localised,
  };

  static LockerStack? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['c'] is! int ||
        json['n'] is! String ||
        json['k'] is! int ||
        (json['c'] as int) < 0 ||
        (json['c'] as int) >= LockerCategory.values.length) {
      return null;
    }
    return LockerStack(
      category: LockerCategory.values[json['c'] as int],
      name: json['n'] as String,
      count: json['k'] as int,
      localised: json['l'] is String ? json['l'] as String : null,
    );
  }
}

/// What the ship locker and the backpack hold.
class LockerState {
  const LockerState({this.shipLocker = const [], this.backpack = const []});

  final List<LockerStack> shipLocker;
  final List<LockerStack> backpack;

  bool get isEmpty => shipLocker.isEmpty && backpack.isEmpty;

  Map<String, Object?> toJson() => {
    'locker': [for (final s in shipLocker) s.toJson()],
    'backpack': [for (final s in backpack) s.toJson()],
  };

  static LockerState? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    List<LockerStack> list(final Object? v) => [
      if (v is List)
        for (final j in v) ?LockerStack.tryFromJson(j),
    ];
    return LockerState(
      shipLocker: list(json['locker']),
      backpack: list(json['backpack']),
    );
  }
}

/// The items of the ship locker and the backpack, folded from the journal.
///
/// `ShipLocker` and `Backpack` (with the content of `ShipLocker.json` and
/// `Backpack.json` as the companion) tell everything; `BackpackChange`,
/// `CollectItems`, `DropItems`, `UseConsumable`, `TransferMicroResources`,
/// `TradeMicroResources`, `BuyMicroResources` and `SellMicroResources` change
/// it in between.
class LockerTracker {
  static const tables = [
    StateTable('commander_locker', _columns, at: 'locker', index: 'position'),
    StateTable(
      'commander_backpack',
      _columns,
      at: 'backpack',
      index: 'position',
    ),
  ];
  static const _columns = {
    'c': 'category INTEGER',
    'n': 'name TEXT',
    'k': 'count INTEGER',
    'l': 'localised TEXT',
  };

  static const events = {
    'ShipLocker',
    'Backpack',
    'BackpackChange',
    'CollectItems',
    'DropItems',
    'UseConsumable',
    'TransferMicroResources',
    'TradeMicroResources',
    'BuyMicroResources',
    'SellMicroResources',
  };

  /// Goes on from the JSON of a [state].
  void restore(final Object? json) {
    clear();
    final state = LockerState.tryFromJson(json);
    if (state == null) return;
    for (final (store, stacks) in [
      (_locker, state.shipLocker),
      (_backpack, state.backpack),
    ]) {
      for (final s in stacks) {
        store['${s.category.index}:${s.name}'] = s;
      }
    }
  }

  final Map<String, LockerStack> _locker = {};
  final Map<String, LockerStack> _backpack = {};

  void clear() {
    _locker.clear();
    _backpack.clear();
  }

  static List<LockerStack> _sorted(final Map<String, LockerStack> m) =>
      m.values.toList()..sort((a, b) {
        final c = a.category.index.compareTo(b.category.index);
        return c != 0 ? c : a.title.compareTo(b.title);
      });

  LockerState get state =>
      LockerState(shipLocker: _sorted(_locker), backpack: _sorted(_backpack));

  static int? _int(final Object? v) => v is num ? v.toInt() : null;

  static void _change(
    final Map<String, LockerStack> store,
    final Object? rawName,
    final LockerCategory? category,
    final int delta, {
    final Object? localised,
  }) {
    if (rawName is! String || rawName.isEmpty || delta == 0) return;
    final name = rawName.toLowerCase();
    // The category is told by the event; else by what is held.
    final cat =
        category ??
        store.values.where((s) => s.name == name).firstOrNull?.category;
    if (cat == null) return;
    final key = '${cat.index}:$name';
    final old = store[key];
    final count = (old?.count ?? 0) + delta;
    if (count <= 0) {
      store.remove(key);
      return;
    }
    store[key] = LockerStack(
      category: cat,
      name: name,
      count: count,
      localised:
          (localised is String && localised.isNotEmpty ? localised : null) ??
          old?.localised,
    );
  }

  void _replace(final Map<String, LockerStack> store, final Object? content) {
    // Without its lists the event only points to a file, which is long
    // another one when an old journal is read.
    if (content is! Map ||
        !LockerCategory.values.any((c) => content[c.fileKey] is List)) {
      return;
    }
    store.clear();
    for (final cat in LockerCategory.values) {
      final list = content[cat.fileKey];
      if (list is! List) continue;
      for (final i in list) {
        if (i is Map && _int(i['Count']) != null) {
          _change(
            store,
            i['Name'],
            cat,
            _int(i['Count'])!,
            localised: i['Name_Localised'],
          );
        }
      }
    }
  }

  void _list(
    final Map<String, LockerStack> store,
    final Object? list,
    final int sign, {
    final String categoryKey = 'Type',
  }) {
    if (list is! List) return;
    for (final i in list) {
      if (i is! Map) continue;
      _change(
        store,
        i['Name'],
        LockerCategory.fromJournal(i[categoryKey]),
        sign * (_int(i['Count']) ?? 0),
        localised: i['Name_Localised'],
      );
    }
  }

  /// Takes the journal event [json] into account, returns whether the
  /// locker or the backpack changed. [companion] is the content of the file a
  /// `ShipLocker` or `Backpack` event announces.
  bool apply(final Map<String, dynamic> json, {final Object? companion}) {
    final event = '${json['event']}'.toLowerCase();
    // Stacks are immutable. Compare by key and count, leaving sorting to
    // the UI and the per-file checkpoint.
    final beforeLocker = Map.of(_locker);
    final beforePack = Map.of(_backpack);
    switch (event) {
      case 'shiplocker':
        _replace(_locker, companion ?? json);
      case 'backpack':
        _replace(_backpack, companion ?? json);
      case 'backpackchange':
        _list(_backpack, json['Added'], 1);
        _list(_backpack, json['Removed'], -1);
      case 'collectitems':
        _change(
          _backpack,
          json['Name'],
          LockerCategory.fromJournal(json['Type']),
          _int(json['Count']) ?? 0,
          localised: json['Name_Localised'],
        );
      case 'dropitems':
        _change(
          _backpack,
          json['Name'],
          LockerCategory.fromJournal(json['Type']),
          -(_int(json['Count']) ?? 0),
        );
      case 'useconsumable':
        _change(
          _backpack,
          json['Name'],
          LockerCategory.fromJournal(json['Type']),
          -1,
        );
      case 'transfermicroresources':
        final transfers = json['Transfers'];
        if (transfers is List) {
          for (final t in transfers) {
            if (t is! Map) continue;
            final count = _int(t['Count']) ?? 0;
            final cat = LockerCategory.fromJournal(t['Category']);
            final toLocker = t['Direction'] == 'ToShipLocker';
            _change(toLocker ? _backpack : _locker, t['Name'], cat, -count);
            _change(
              toLocker ? _locker : _backpack,
              t['Name'],
              cat,
              count,
              localised: t['Name_Localised'],
            );
          }
        }
      case 'trademicroresources':
        _list(_locker, json['Offered'], -1, categoryKey: 'Category');
        // `Received` is a single item: `Received`, `Count`, `Category`.
        final received = json['Received'];
        if (received is String) {
          _change(
            _locker,
            received,
            LockerCategory.fromJournal(json['Category']),
            _int(json['Count']) ?? 0,
          );
        }
      case 'buymicroresources':
        if (json['MicroResources'] is List) {
          _list(_locker, json['MicroResources'], 1, categoryKey: 'Category');
        } else {
          _change(
            _locker,
            json['Name'],
            LockerCategory.fromJournal(json['Category']),
            _int(json['Count']) ?? 0,
            localised: json['Name_Localised'],
          );
        }
      case 'sellmicroresources':
        _list(_locker, json['MicroResources'], -1, categoryKey: 'Category');
    }
    return _changed(beforeLocker, _locker) || _changed(beforePack, _backpack);
  }

  static bool _changed(
    Map<String, LockerStack> before,
    Map<String, LockerStack> after,
  ) {
    if (before.length != after.length) return true;
    for (final key in before.keys) {
      if (before[key]!.count != after[key]?.count) return true;
    }
    return false;
  }
}
