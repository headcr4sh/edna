import 'package:edna/crime/crime_text.dart';
import 'package:edna/feed/feed_model.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/powerplay/faction_text.dart' show factionStateName;
import 'package:material_ui/material_ui.dart' show IconData, Icons;

/// [entry] in words, in the language of this device.
String feedText(final FeedEntry entry) {
  final a = entry.args;
  String str(final String key) => '${a[key] ?? '?'}';
  String credits(final String key) =>
      a[key] is int ? formatCredits(a[key] as int) : '';
  return switch (entry.kind) {
    'interdicted' when a['by'] != null => tr('Interdicted by {by}', {
      'by': str('by'),
    }),
    'interdicted' => tr('Interdicted'),
    'submitted' when a['by'] != null => tr('Submitted to {by}', {
      'by': str('by'),
    }),
    'submitted' => tr('Submitted to the interdiction'),
    'underAttack' => tr('Under attack'),
    'hull' => tr('Hull at {percent}%', {'percent': str('percent')}),
    'shieldsUp' => tr('Shields are back up'),
    'shieldsDown' => tr('Shields down'),
    'heatWarning' => tr('Heat warning'),
    'heatDamage' => tr('Taking heat damage'),
    'cockpitBreached' => tr('Cockpit breached'),
    'died' when a['killer'] != null => tr('Ship destroyed by {killer}', {
      'killer': str('killer'),
    }),
    'died' => tr('Ship destroyed'),
    'fuelFull' => tr('Fuel tanks full'),
    'lowFuel' => tr('Low fuel'),
    'danger' => tr('Danger'),
    'interdiction' => tr('Interdiction attempt'),
    'dockingGranted' when a['pad'] != null && a['clock'] != null => tr(
      'Docking granted at {station}, pad {pad}, {where}',
      {
        'station': str('station'),
        'pad': str('pad'),
        'where': switch (a['distance']) {
          'near' => tr("{clock} o'clock near", {'clock': str('clock')}),
          'mid' => tr("{clock} o'clock mid", {'clock': str('clock')}),
          _ => tr("{clock} o'clock far", {'clock': str('clock')}),
        },
      },
    ),
    'dockingGranted' when a['pad'] != null => tr(
      'Docking granted at {station}, pad {pad}',
      {'station': str('station'), 'pad': str('pad')},
    ),
    'dockingGranted' => tr('Docking granted at {station}', {
      'station': str('station'),
    }),
    'dockingDenied' => tr('Docking denied at {station}: {reason}', {
      'station': str('station'),
      'reason': _dockingDenied(a['reason']),
    }),
    'dockingTimeout' => tr('Docking request at {station} timed out', {
      'station': str('station'),
    }),
    'missionAccepted' => tr('Mission accepted: {title}', {
      'title': str('title'),
    }),
    'missionCompleted' when a['reward'] is int => tr(
      'Mission completed: {title} ({credits})',
      {'title': str('title'), 'credits': credits('reward')},
    ),
    'missionCompleted' => tr('Mission completed: {title}', {
      'title': str('title'),
    }),
    'missionFailed' => tr('Mission failed: {title}', {'title': str('title')}),
    'missionRedirected' => tr(
      'Mission redirected: hand in at {station}, {system}',
      {'station': str('station'), 'system': str('system')},
    ),
    'missionExpiring' => tr('Mission expires in {minutes} min: {title}', {
      'minutes': str('minutes'),
      'title': str('title'),
    }),
    'bounty' => tr('Bounty on {target}: {credits}', {
      'target': str('target'),
      'credits': credits('reward'),
    }),
    'crime' when a['fine'] is int => tr('Crime: {crime}, fine {credits}', {
      'crime': crimeName(str('crime')),
      'credits': credits('fine'),
    }),
    'crime' when a['bounty'] is int => tr('Crime: {crime}, bounty {credits}', {
      'crime': crimeName(str('crime')),
      'credits': credits('bounty'),
    }),
    'crime' => tr('Crime: {crime}', {'crime': crimeName(str('crime'))}),
    'redeemed' when a['type'] == 'bounty' => tr(
      'Bounty vouchers redeemed: {credits}',
      {'credits': credits('reward')},
    ),
    'redeemed' when a['type'] == 'CombatBond' => tr(
      'Combat bonds redeemed: {credits}',
      {'credits': credits('reward')},
    ),
    'redeemed' => tr('Vouchers redeemed: {credits}', {
      'credits': credits('reward'),
    }),
    'finesPaid' => tr('Fines paid: {credits}', {'credits': credits('reward')}),
    'bountiesPaid' => tr('Bounties paid: {credits}', {
      'credits': credits('reward'),
    }),
    'promotion' => tr('Promoted: {discipline} {rank}', {
      'discipline': tr(str('discipline')),
      'rank': tr(str('rank')),
    }),
    'engineer' when a['rank'] is int => tr('{engineer}: grade {rank}', {
      'engineer': str('engineer'),
      'rank': str('rank'),
    }),
    'engineer' => tr('{engineer}: {progress}', {
      'engineer': str('engineer'),
      'progress': _engineerProgress(a['progress']),
    }),
    'allBodiesFound' => tr('All {count} bodies found in {system}', {
      'count': str('count'),
      'system': str('system'),
    }),
    'mapped' when a['efficient'] == true => tr(
      '{body} mapped with {probes} probes, efficiently',
      {'body': str('body'), 'probes': str('probes')},
    ),
    'mapped' => tr('{body} mapped with {probes} probes', {
      'body': str('body'),
      'probes': str('probes'),
    }),
    'screenshot' => [
      entry.isConvertingScreenshot
          ? tr('Converting screenshot…')
          : tr('Screenshot taken'),
      ?a['location'],
    ].join(' · '),
    'directMessage' => tr('CMDR {from}: {text}', {
      'from': str('from'),
      'text': str('text'),
    }),
    'carrierJump' => tr('Carrier jump to {system} requested', {
      'system': str('system'),
    }),
    'motherlode' => tr('Motherlode: {material}', {'material': str('material')}),
    'factionState' => _factionState(a),
    'communityGoal' => tr('Community goal {title}: tier {tier} reached', {
      'title': str('title'),
      'tier': str('tier'),
    }),
    _ => entry.kind,
  };
}

String _dockingDenied(final Object? reason) => switch (reason) {
  'NoSpace' => tr('no free pad'),
  'TooLarge' => tr('ship too large'),
  'Hostile' => tr('hostile'),
  'Offences' => tr('offences'),
  'Distance' => tr('too far away'),
  'ActiveFighter' => tr('fighter deployed'),
  'JumpImminent' => tr('carrier about to jump'),
  'RestrictedAccess' => tr('restricted access'),
  'DockOffline' => tr('docking offline'),
  _ => tr('no reason given'),
};

String _engineerProgress(final Object? progress) => switch (progress) {
  'Invited' => tr('invited'),
  'Known' => tr('known'),
  'Unlocked' => tr('unlocked'),
  'Barred' => tr('barred'),
  _ => '${progress ?? '?'}',
};

/// A faction state change since the last visit, see `FactionWatch`.
String _factionState(final Map<String, Object?> a) {
  String states(final Object? v) => [
    if (v is List)
      for (final s in v) factionStateName('$s'),
  ].join(', ');
  final started = states(a['started']);
  final ended = states(a['ended']);
  final args = {
    'faction': '${a['faction'] ?? '?'}',
    'system': '${a['system'] ?? '?'}',
    'started': started,
    'ended': ended,
  };
  if (started.isEmpty) return tr('{faction} ({system}): {ended} ended', args);
  if (ended.isEmpty) return tr('{faction} ({system}): {started} began', args);
  return tr('{faction} ({system}): {started} began, {ended} ended', args);
}

/// The name of [category] in the language of the app.
String feedCategoryName(final FeedCategory category) => switch (category) {
  FeedCategory.combat => tr('Combat'),
  FeedCategory.ship => tr('Ship'),
  FeedCategory.docking => tr('Docking'),
  FeedCategory.missions => tr('Missions'),
  FeedCategory.crime => tr('Crime'),
  FeedCategory.exploration => tr('Exploration'),
  FeedCategory.comms => tr('Comms'),
  FeedCategory.commander => tr('Commander'),
  FeedCategory.carrier => tr('Fleet carrier'),
  FeedCategory.mining => tr('Mining'),
  FeedCategory.factions => tr('Factions'),
  FeedCategory.camera => tr('Camera Suite'),
};

IconData feedCategoryIcon(final FeedCategory category) => switch (category) {
  FeedCategory.combat => Icons.gps_fixed,
  FeedCategory.ship => Icons.rocket_launch_outlined,
  FeedCategory.docking => Icons.anchor,
  FeedCategory.missions => Icons.assignment_outlined,
  FeedCategory.crime => Icons.gavel,
  FeedCategory.exploration => Icons.travel_explore,
  FeedCategory.comms => Icons.mail_outline,
  FeedCategory.commander => Icons.military_tech_outlined,
  FeedCategory.carrier => Icons.directions_boat_outlined,
  FeedCategory.mining => Icons.diamond_outlined,
  FeedCategory.factions => Icons.account_balance_outlined,
  FeedCategory.camera => Icons.photo_camera_outlined,
};
