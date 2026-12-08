import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/ship/module_names.dart';
import 'package:edna/ship/ship_model.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The ship with its figures and its modules, grouped by slot class, each
/// with a health bar.
class LoadoutPanel extends StatelessWidget {
  const LoadoutPanel(this.ship, {super.key});

  final ShipLoadout? ship;

  static String shipTypeName(final String type) => type.isEmpty
      ? type
      : type
            .split('_')
            .map(
              (final p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1),
            )
            .join(' ');

  @override
  Widget build(final BuildContext context) {
    final ship = this.ship;
    if (ship == null) {
      return EdnaTheme.buildPanel(
        children: [
          EdnaTheme.buildHeader(tr('Ship & Loadout'), Icons.rocket_launch),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr('NO SHIP DATA RECEIVED YET.')),
          ),
        ],
      );
    }
    final title = [
      if (ship.name != null) ship.name!,
      if (ship.ident != null) '[${ship.ident}]',
    ].join(' ');
    final groups = <SlotClass, List<ShipModule>>{};
    for (final m in ship.modules) {
      if (isCosmeticSlot(m.slot)) continue;
      groups.putIfAbsent(slotClassOf(m.slot), () => []).add(m);
    }
    const order = [
      (SlotClass.hardpoint, 'Hardpoints'),
      (SlotClass.utility, 'Utility mounts'),
      (SlotClass.core, 'Core internals'),
      (SlotClass.optional, 'Optional internals'),
      (SlotClass.other, 'Other'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EdnaTheme.buildPanel(
          children: [
            EdnaTheme.buildHeader(tr('Ship & Loadout'), Icons.rocket_launch),
            _fact(tr('Ship'), shipTypeName(ship.ship)),
            if (title.isNotEmpty) _fact(tr('Name'), title),
            if (ship.hullHealth != null)
              _fact(
                tr('Hull'),
                '${(ship.hullHealth! * 100).round()} %',
                key: const ValueKey('ship-hull'),
              ),
            if (ship.rebuy != null)
              _fact(tr('Rebuy'), formatCredits(ship.rebuy!)),
            if (ship.hullValue != null || ship.modulesValue != null)
              _fact(
                tr('Value'),
                formatCredits((ship.hullValue ?? 0) + (ship.modulesValue ?? 0)),
              ),
            if (ship.maxJumpRange != null)
              _fact(
                tr('Jump range'),
                '${ship.maxJumpRange!.toStringAsFixed(2)} ${tr('ly')}',
              ),
            if (ship.fuelMain != null)
              _fact(tr('Fuel capacity'), '${ship.fuelMain} t'),
            if (ship.cargoCapacity != null)
              _fact(tr('Cargo capacity'), '${ship.cargoCapacity} t'),
          ],
        ),
        for (final (kind, label) in order)
          if (groups[kind] case final modules?)
            EdnaTheme.buildPanel(
              children: [
                EdnaTheme.buildHeader(
                  tr(label),
                  Icons.settings_input_component,
                ),
                for (final m in modules) _ModuleRow(m),
              ],
            ),
      ],
    );
  }

  Widget _fact(final String label, final String value, {final Key? key}) =>
      Padding(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow(this.module);

  final ShipModule module;

  @override
  Widget build(final BuildContext context) {
    final health = module.health;
    final color = health == null || health >= 0.5
        ? EdnaTheme.orange
        : EdnaTheme.danger;
    final details = [
      if (module.blueprint != null)
        '${module.blueprint}${module.grade != null ? ' G${module.grade}' : ''}',
      if (module.power != null) '${module.power!.toStringAsFixed(2)} MW',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  moduleName(module.item),
                  style: TextStyle(
                    color: module.on == false ? EdnaTheme.textDisabled : null,
                  ),
                ),
              ),
              if (health != null) Text('${(health * 100).round()} %'),
            ],
          ),
          if (details.isNotEmpty)
            Text(details, style: const TextStyle(fontSize: 11)),
          if (health != null)
            LinearProgressIndicator(
              key: ValueKey('module-health-${module.slot}'),
              value: health.clamp(0.0, 1.0),
              color: color,
            ),
        ],
      ),
    );
  }
}
