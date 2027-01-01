import 'package:edna/commander/equipment.dart';
import 'package:edna/commander/ranks.dart' show RankKind;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

const _suits = {
  'flightsuit': 'Flight Suit',
  'utilitysuit': 'Maverick Suit',
  'explorationsuit': 'Artemis Suit',
  'tacticalsuit': 'Dominator Suit',
};

/// The names of the modifications of suits and weapons, as EDDI has them
/// (`SuitMod`, `HandWeaponMod`), see doc/eddi.md.
const _mods = {
  'suit_adsmovementspeed': 'Combat Movement Speed',
  'suit_backpackcapacity': 'Extra Backpack Capacity',
  'suit_improvedarmourrating': 'Damage Resistance',
  'suit_improvedjumpassist': 'Improved Jump Assist',
  'suit_improvedradar': 'Enhanced Tracking',
  'suit_increasedammoreserves': 'Extra Ammo Capacity',
  'suit_increasedbatterycapacity': 'Improved Battery Capacity',
  'suit_increasedmeleedamage': 'Added Melee Damage',
  'suit_increasedo2capacity': 'Increased Air Reserves',
  'suit_increasedshieldregen': 'Faster Shield Regeneration',
  'suit_increasedsprintduration': 'Increased Sprint Duration',
  'suit_nightvision': 'Night Vision',
  'suit_quieterfootsteps': 'Quieter Footsteps',
  'suit_reducedtoolbatteryconsumption': 'Reduced Tool Battery Consumption',
  'weapon_accuracy': 'Hip Fire Accuracy',
  'weapon_backpackreloading': 'Stowed Reloading',
  'weapon_clipsize': 'Magazine Size',
  'weapon_handling': 'Faster Handling',
  'weapon_headshotdamage': 'Headshot Damage',
  'weapon_range': 'Greater Range',
  'weapon_reloadspeed': 'Reload Speed',
  'weapon_scope': 'Scope',
  'weapon_stability': 'Stability',
  'weapon_suppression_pressurised': 'Noise Suppressor',
  'weapon_suppression_unpressurised': 'Audio Masking',
};

/// The name of the modification [symbol] in the language of the app; one
/// E.D.N.A. does not know stays readable.
String gearModName(final String symbol) {
  final name =
      _mods[symbol] ??
      _mods[symbol.replaceFirst(RegExp('_(kinetic|laser|plasma)'), '')];
  return name != null ? tr(name) : symbol.replaceAll('_', ' ');
}

String gearName(final Gear gear) => [
  if (_suits[gear.type] case final name?)
    tr(name)
  else
    gear.name ?? gear.type.replaceAll('_', ' '),
  if (gear.grade case final grade?) 'G$grade',
].join(' ');

/// The sets of suits and weapons, then what is in none of them.
class SuitsView extends StatelessWidget {
  const SuitsView(this.equipment, {super.key});

  final Equipment equipment;

  @override
  Widget build(final BuildContext context) {
    final e = equipment;
    if (!e.hasGear) return const SizedBox.shrink();
    final loadouts = e.loadouts.entries.toList()
      ..sort((a, b) {
        if (a.value.current != b.value.current) return a.value.current ? -1 : 1;
        return a.key.compareTo(b.key);
      });
    final used = {
      for (final l in e.loadouts.values) ...[?l.suit, ...l.weapons.values],
    };
    final others = [
      for (final gear in [e.suits, e.weapons])
        for (final MapEntry(:key, :value) in gear.entries)
          if (!used.contains(key)) value,
    ];
    return EdnaPanel(
      key: const ValueKey('suits'),
      title: tr('Suits & weapons'),
      children: [
        for (final MapEntry(key: id, value: loadout) in loadouts)
          Padding(
            key: ValueKey('suit-loadout-$id'),
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  [
                    ?loadout.name,
                    if (loadout.current) tr('(worn last)'),
                  ].join(' '),
                  style: TextStyle(
                    color: EdnaTheme.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (e.suits[loadout.suit] case final suit?) _GearRow(suit),
                for (final weapon in loadout.weapons.values)
                  if (e.weapons[weapon] case final gear?) _GearRow(gear),
              ],
            ),
          ),
        if (others.isNotEmpty) ...[
          Text(
            tr('In no loadout'),
            style: TextStyle(
              color: EdnaTheme.orange,
              fontWeight: FontWeight.bold,
            ),
          ),
          for (final gear in others) _GearRow(gear),
        ],
      ],
    );
  }
}

class _GearRow extends StatelessWidget {
  const _GearRow(this.gear);

  final Gear gear;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 12, top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(gearName(gear)),
        if (gear.mods.isNotEmpty)
          Text(
            gear.mods.map(gearModName).join(' · '),
            style: TextStyle(
              color: EdnaTheme.label,
              fontSize: EdnaTheme.fontSmall,
            ),
          ),
      ],
    ),
  );
}

/// The pilots the commander hired.
class CrewView extends StatelessWidget {
  const CrewView(this.equipment, {super.key});

  final Equipment equipment;

  @override
  Widget build(final BuildContext context) => equipment.crew.isEmpty
      ? const SizedBox.shrink()
      : EdnaPanel(
          key: const ValueKey('crew'),
          title: tr('Crew'),
          children: [
            for (final MapEntry(key: id, value: pilot)
                in equipment.crew.entries)
              ListTile(
                key: ValueKey('crew-$id'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_outline),
                title: Text(pilot.name),
                subtitle: switch ([
                  if (RankKind.combat.nameOf(pilot.combatRank ?? -1)
                      case final rank?)
                    tr(rank),
                  ?pilot.faction,
                  if (pilot.active case final active?)
                    active ? tr('On duty') : tr('On shore leave'),
                ]) {
                  [] => null,
                  final facts => Text(facts.join(' · ')),
                },
              ),
          ],
        );
}
