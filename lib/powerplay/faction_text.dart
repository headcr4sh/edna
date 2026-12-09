import 'package:edna/l10n/tr.dart';

/// The name of a Powerplay state of a system, translated.
String powerplayStateName(final String state) => switch (state) {
  'Unoccupied' => tr('Unoccupied'),
  'Exploited' => tr('Exploited'),
  'Fortified' => tr('Fortified'),
  'Stronghold' => tr('Stronghold'),
  'Contested' => tr('Contested'),
  'Controlled' => tr('Controlled'),
  'HomeSystem' => tr('Headquarters'),
  'Prepared' => tr('Prepared'),
  'InPrepareRadius' => tr('In preparation range'),
  'Turmoil' => tr('Turmoil'),
  _ => state,
};

/// The name of a state of a minor faction (`CivilWar`, `PirateAttack`, ...),
/// translated; an unknown one is spelt out from its parts.
String factionStateName(final String state) => switch (state) {
  'Blight' => tr('Blight'),
  'Boom' => tr('Boom'),
  'Bust' => tr('Bust'),
  'CivilLiberty' => tr('Civil liberty'),
  'CivilUnrest' => tr('Civil unrest'),
  'CivilWar' => tr('Civil war'),
  'ColdWar' => tr('Cold war'),
  'Colonisation' => tr('Colonisation'),
  'Drought' => tr('Drought'),
  'Election' => tr('Election'),
  'Expansion' => tr('Expansion'),
  'Famine' => tr('Famine'),
  'HistoricEvent' => tr('Historic event'),
  'InfrastructureFailure' => tr('Infrastructure failure'),
  'Investment' => tr('Investment'),
  'Lockdown' => tr('Lockdown'),
  'NaturalDisaster' => tr('Natural disaster'),
  'Outbreak' => tr('Outbreak'),
  'PirateAttack' => tr('Pirate attack'),
  'PublicHoliday' => tr('Public holiday'),
  'Retreat' => tr('Retreat'),
  'Revolution' => tr('Revolution'),
  'TechnologicalLeap' => tr('Technological leap'),
  'TerroristAttack' => tr('Terrorist attack'),
  'TradeWar' => tr('Trade war'),
  'War' => tr('War'),
  _ => state.replaceAllMapped(RegExp('(?<=[a-z])(?=[A-Z])'), (_) => ' '),
};
