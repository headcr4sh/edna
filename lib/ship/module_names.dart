import 'package:edna/l10n/tr.dart';
import 'package:edna/ship/module_catalogue.dart';

/// Where a module sits on the ship, see [slotClassOf].
enum SlotClass { hardpoint, utility, core, optional, other }

/// The class of the slot [slot] (a journal slot name like `MediumHardpoint2`,
/// `PowerPlant` or `Slot03_Size4`).
SlotClass slotClassOf(final String slot) {
  final s = slot.toLowerCase();
  if (s.startsWith('tinyhardpoint')) return SlotClass.utility;
  if (s.contains('hardpoint')) return SlotClass.hardpoint;
  if (s.startsWith('slot')) return SlotClass.optional;
  const core = {
    'powerplant',
    'mainengines',
    'frameshiftdrive',
    'lifesupport',
    'powerdistributor',
    'radar',
    'fueltank',
  };
  if (core.contains(s)) return SlotClass.core;
  return SlotClass.other;
}

/// Whether [slot] holds something cosmetic, which the loadout does not list.
bool isCosmeticSlot(final String slot) {
  final s = slot.toLowerCase();
  return s.startsWith('paintjob') ||
      s.startsWith('decal') ||
      s.startsWith('vanity') ||
      s.startsWith('enginecolour') ||
      s.startsWith('weaponcolour') ||
      s.startsWith('shipkit') ||
      s.startsWith('shipname') ||
      s.startsWith('shipid') ||
      s == 'vesselvoice' ||
      s == 'cockpit' ||
      s == 'cargohatch';
}

/// Rating letters by module class: class 1 is E, class 5 is A.
const _ratings = ['E', 'D', 'C', 'B', 'A'];

/// Internal name part (after `int_` and before the size) to English name.
const Map<String, String> _internal = {
  'powerplant': 'Power Plant',
  'engine': 'Thrusters',
  'hyperdrive': 'Frame Shift Drive',
  'lifesupport': 'Life Support',
  'powerdistributor': 'Power Distributor',
  'sensors': 'Sensors',
  'shieldgenerator': 'Shield Generator',
  'cargorack': 'Cargo Rack',
  'corrosionproofcargorack': 'Corrosion Resistant Cargo Rack',
  'fueltank': 'Fuel Tank',
  'hullreinforcement': 'Hull Reinforcement Package',
  'modulereinforcement': 'Module Reinforcement Package',
  'shieldcellbank': 'Shield Cell Bank',
  'repairer': 'Auto Field-Maintenance Unit',
  'dockingcomputer': 'Docking Computer',
  'detailedsurfacescanner': 'Detailed Surface Scanner',
  'fuelscoop': 'Fuel Scoop',
  'dronecontrol_refinery': 'Refinery',
  'buggybay': 'Planetary Vehicle Hangar',
  'fighterbay': 'Fighter Hangar',
  'passengercabin': 'Passenger Cabin',
  'planetapproachsuite': 'Planetary Approach Suite',
  'stellarbodydiscoveryscanner': 'Discovery Scanner',
  'supercruiseassist': 'Supercruise Assist',
  'dronecontrol_collection': 'Collector Limpet Controller',
  'dronecontrol_prospector': 'Prospector Limpet Controller',
  'dronecontrol_fueltransfer': 'Fuel Transfer Limpet Controller',
  'dronecontrol_resourcesiphon': 'Hatch Breaker Limpet Controller',
  'dronecontrol_repair': 'Repair Limpet Controller',
  'dronecontrol_decontamination': 'Decontamination Limpet Controller',
  'metaalloyhullreinforcement': 'Meta Alloy Hull Reinforcement',
  'guardianpowerplant': 'Guardian Hybrid Power Plant',
  'guardianpowerdistributor': 'Guardian Hybrid Power Distributor',
  'guardianfsdbooster': 'Guardian FSD Booster',
  'guardianmodulereinforcement': 'Guardian Module Reinforcement',
  'guardianhullreinforcement': 'Guardian Hull Reinforcement',
  'expmodulestabiliser': 'Experimental Weapon Stabiliser',
  'detailedsurfacescannerv2': 'Detailed Surface Scanner',
};

/// Weapon base names (`hpt_<base>_<mount>_<size>`).
const Map<String, String> _hardpoints = {
  'pulselaser': 'Pulse Laser',
  'pulselaserburst': 'Burst Laser',
  'beamlaser': 'Beam Laser',
  'multicannon': 'Multi-Cannon',
  'cannon': 'Cannon',
  'plasmaaccelerator': 'Plasma Accelerator',
  'railgun': 'Rail Gun',
  'slugshot': 'Fragment Cannon',
  'basicmissilerack': 'Missile Rack',
  'advancedtorppylon': 'Torpedo Pylon',
  'dumbfiremissilerack': 'Missile Rack',
  'drunkmissilerack': 'Pack-Hound Missile Rack',
  'mininglaser': 'Mining Laser',
  'miningtoolv1': 'Mining Laser',
  'mrascanner': 'Pulse Wave Analyser',
  'cargoscanner': 'Manifest Scanner',
  'cloudscanner': 'Frame Shift Wake Scanner',
  'crimescanner': 'Kill Warrant Scanner',
  'shieldbooster': 'Shield Booster',
  'chafflauncher': 'Chaff Launcher',
  'electroniccountermeasure': 'Electronic Countermeasure',
  'heatsinklauncher': 'Heat Sink Launcher',
  'plasmapointdefence': 'Point Defence',
  'xenoscanner': 'Xeno Scanner',
  'mining_abrblstr': 'Abrasion Blaster',
  'mining_seismchrgwarhd': 'Seismic Charge Launcher',
  'mining_subsurfdispmisle': 'Sub-Surface Displacement Missile',
  'antiunknownshutdown': 'Shutdown Field Neutraliser',
  'guardian_gausscannon': 'Guardian Gauss Cannon',
  'guardian_plasmalauncher': 'Guardian Plasma Charger',
  'guardian_shardcannon': 'Guardian Shard Cannon',
  'flakmortar': 'Remote Release Flak Launcher',
  'flechettelauncher': 'Remote Release Flechette Launcher',
  'dumbfiremissilerack_rapid': 'Missile Rack',
};

const _mounts = {'fixed': 'Fixed', 'gimbal': 'Gimballed', 'turret': 'Turreted'};
const _sizes = {
  'tiny': 'Tiny',
  'small': 'Small',
  'medium': 'Medium',
  'large': 'Large',
  'huge': 'Huge',
};

String _capitalised(final String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The name of the module with the internal name [item] (e.g.
/// `int_hyperdrive_size5_class5` is "5A Frame Shift Drive"). Names not in the
/// table fall back to the symbol itself.
String moduleName(final String item) {
  final lower = item.toLowerCase();
  // Known modules by EDCD's table; the patterns below are for the rest.
  if (fdevModules[lower] case (
    final cls,
    final rating,
    final name,
    final mount,
  )) {
    if (lower.startsWith('int_')) return '$cls$rating ${tr(name)}';
    if (lower.startsWith('hpt_')) {
      final size = switch (cls) {
        1 => 'Small',
        2 => 'Medium',
        3 => 'Large',
        4 => 'Huge',
        _ => null,
      };
      final parts = [
        ?mount == null ? null : tr(mount),
        ?size == null ? null : tr(size),
      ];
      return parts.isEmpty ? tr(name) : '${tr(name)} (${parts.join(', ')})';
    }
    return tr(name);
  }
  final internal = RegExp(
    r'^int_(.+?)_size(\d+)(?:_class(\d+))?(?:_.*)?$',
  ).firstMatch(lower);
  if (internal != null) {
    final base = _internal[internal.group(1)!];
    if (base != null) {
      final size = internal.group(2)!;
      final cls = int.tryParse(internal.group(3) ?? '');
      final rating = cls != null && cls >= 1 && cls <= 5
          ? _ratings[cls - 1]
          : '';
      return '$size$rating ${tr(base)}';
    }
    return item;
  }
  final hp = RegExp(
    r'^hpt_(.+?)(?:_(fixed|gimbal|turret))?_(\w+?)(?:_\d+)?$',
  ).firstMatch(lower);
  if (hp != null) {
    final base = _hardpoints[hp.group(1)!];
    if (base != null) {
      final parts = [
        if (hp.group(2) != null) tr(_mounts[hp.group(2)!]!),
        if (_sizes[hp.group(3)!] != null) tr(_sizes[hp.group(3)!]!),
      ];
      final suffix = parts.isEmpty ? '' : ' (${parts.join(', ')})';
      return '${tr(base)}$suffix';
    }
    return item;
  }
  return item.isEmpty ? item : _capitalised(item);
}

/// The English names `moduleName` knows - for the German table.
Iterable<String> get moduleBaseNames => [
  ..._internal.values,
  ..._hardpoints.values,
  ..._mounts.values,
  ..._sizes.values,
];
