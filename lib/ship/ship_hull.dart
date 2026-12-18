import 'package:edna/codex/coriolis_catalogue.dart';
import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/l10n/tr.dart';
import 'package:edna/ship/module_catalogue.dart';

String get hullEstimateHint => tr(
  'Estimated from the last hull reading, repaired points and fitted armour and reinforcements using Coriolis data.',
);

/// RepairDrone reports points, whereas Loadout and HullDamage report a share.
/// Bulkheads boost base armour by a percentage. Reinforcement packages add
/// flat points. Engineering values already include the stock effect.
double? hullCapacity(String ship, Object? modules) {
  final name = shipTypeName(ship);
  // EDCD/coriolis-data 6249150e98 has two hulls missing from the bundled
  // release. Prefer the catalogue as soon as it covers them.
  final base =
      coriolisShips[name]?.armour ??
      switch (name) {
        'Lynx Highliner' => 350.0,
        'Anaconda Mk II' => 745.0,
        _ => null,
      };
  if (base == null || modules is! List) return null;
  double? boost;
  var extra = 0.0;
  for (final m in modules.whereType<Map<Object?, Object?>>()) {
    final symbol = m['Item'];
    if (symbol is! String) return null;
    final item = symbol.toLowerCase();
    final armour = m['Slot'] == 'Armour';
    if (!armour && !item.contains('hullreinforcement')) continue;
    final engineering = m['Engineering'];
    final modifiers = engineering is Map ? engineering['Modifiers'] : null;
    final label = armour
        ? 'DefenceModifierHealthMultiplier'
        : 'DefenceModifierHealthAddition';
    final modified = modifiers is List
        ? modifiers
              .whereType<Map<Object?, Object?>>()
              .where((e) => e['Label'] == label)
              .firstOrNull
        : null;
    final value = modified?['Value'];
    if (modified != null && (value is! num || !value.isFinite)) return null;
    if (armour) {
      // Stock hullboost in EDCD's coriolis-data ships, including Mk II.
      boost = value is num
          ? value / 100
          : switch (item.split('_armour_').last) {
              'grade1' || 'grade1_default' => .8,
              'grade2' => 1.52,
              'grade3' || 'mirrored' || 'reactive' => 2.5,
              _ => null,
            };
    } else if (value is num) {
      extra += value;
    } else {
      final module = fdevModules[item];
      if (module == null) return null;
      final (size, rating, name, _) = module;
      final points = coriolisModules[name]
          ?.where((v) => v.size == size && v.rating == rating)
          .firstOrNull
          ?.stats['hullreinforcement'];
      if (points == null) return null;
      extra += points;
    }
  }
  if (boost == null) return null;
  final total = base * (1 + boost) + extra;
  return total.isFinite && total > 0 ? total : null;
}
