import 'package:edna/l10n/tr.dart';

/// How the value of a statistic reads.
enum StatFormat { count, credits, duration, lightYears, metres, ratio, text }

/// The English titles of the categories of the journal's `Statistics` event,
/// in the order the game shows them.
const Map<String, String> statisticCategories = {
  'Bank_Account': 'Bank account',
  'Combat': 'Combat',
  'Crime': 'Crime',
  'Smuggling': 'Smuggling',
  'Trading': 'Trading',
  'Mining': 'Mining',
  'Exploration': 'Exploration',
  'Passengers': 'Passengers',
  'Search_And_Rescue': 'Search and rescue',
  'TG_ENCOUNTERS': 'Thargoid encounters',
  'Crafting': 'Crafting',
  'Crew': 'Crew',
  'Multicrew': 'Multicrew',
  'Material_Trader_Stats': 'Material trader',
  'CQC': 'CQC',
  'Exobiology': 'Exobiology',
  'FLEETCARRIER': 'Fleet carrier',
  'Squadron': 'Squadron',
};

/// The English labels of the statistics and how their values read, by their
/// key in the journal. Statistics not listed here show their key.
const Map<String, (String, StatFormat)> statisticLabels = {
  // Bank_Account
  'Current_Wealth': ('Current wealth', StatFormat.credits),
  'Spent_On_Ships': ('Spent on ships', StatFormat.credits),
  'Spent_On_Outfitting': ('Spent on outfitting', StatFormat.credits),
  'Spent_On_Repairs': ('Spent on repairs', StatFormat.credits),
  'Spent_On_Fuel': ('Spent on fuel', StatFormat.credits),
  'Spent_On_Ammo_Consumables': (
    'Spent on ammunition and consumables',
    StatFormat.credits,
  ),
  'Insurance_Claims': ('Insurance claims', StatFormat.count),
  'Spent_On_Insurance': ('Spent on insurance', StatFormat.credits),
  'Owned_Ship_Count': ('Ships owned', StatFormat.count),
  'Spent_On_Suits': ('Spent on suits', StatFormat.credits),
  'Spent_On_Weapons': ('Spent on weapons', StatFormat.credits),
  'Spent_On_Suit_Consumables': (
    'Spent on suit consumables',
    StatFormat.credits,
  ),
  'Suits_Owned': ('Suits owned', StatFormat.count),
  'Weapons_Owned': ('Weapons owned', StatFormat.count),
  'Spent_On_Premium_Stock': ('Spent on premium stock', StatFormat.credits),
  'Premium_Stock_Bought': ('Premium stock bought', StatFormat.count),
  // Combat
  'Bounties_Claimed': ('Bounties claimed', StatFormat.count),
  'Bounty_Hunting_Profit': ('Bounty hunting profit', StatFormat.credits),
  'Combat_Bonds': ('Combat bonds', StatFormat.count),
  'Combat_Bond_Profits': ('Combat bond profits', StatFormat.credits),
  'Assassinations': ('Assassinations', StatFormat.count),
  'Assassination_Profits': ('Assassination profits', StatFormat.credits),
  'Highest_Single_Reward': ('Highest single reward', StatFormat.credits),
  'Skimmers_Killed': ('Skimmers killed', StatFormat.count),
  'OnFoot_Combat_Bonds': ('Combat bonds on foot', StatFormat.count),
  'OnFoot_Combat_Bonds_Profits': (
    'Combat bond profits on foot',
    StatFormat.credits,
  ),
  'OnFoot_Vehicles_Destroyed': ('Vehicles destroyed on foot', StatFormat.count),
  'OnFoot_Ships_Destroyed': ('Ships destroyed on foot', StatFormat.count),
  'Dropships_Taken': ('Dropships taken', StatFormat.count),
  'Dropships_Booked': ('Dropships booked', StatFormat.count),
  'Dropships_Cancelled': ('Dropships cancelled', StatFormat.count),
  'ConflictZone_High': ('High intensity conflict zones', StatFormat.count),
  'ConflictZone_Medium': ('Medium intensity conflict zones', StatFormat.count),
  'ConflictZone_Low': ('Low intensity conflict zones', StatFormat.count),
  'ConflictZone_Total': ('Conflict zones', StatFormat.count),
  'ConflictZone_High_Wins': (
    'High intensity conflict zones won',
    StatFormat.count,
  ),
  'ConflictZone_Medium_Wins': (
    'Medium intensity conflict zones won',
    StatFormat.count,
  ),
  'ConflictZone_Low_Wins': (
    'Low intensity conflict zones won',
    StatFormat.count,
  ),
  'ConflictZone_Total_Wins': ('Conflict zones won', StatFormat.count),
  'Settlement_Defended': ('Settlements defended', StatFormat.count),
  'Settlement_Conquered': ('Settlements conquered', StatFormat.count),
  'OnFoot_Skimmers_Killed': ('Skimmers killed on foot', StatFormat.count),
  'OnFoot_Scavs_Killed': ('Scavengers killed on foot', StatFormat.count),
  // Crime
  'Notoriety': ('Notoriety', StatFormat.count),
  'Fines': ('Fines', StatFormat.count),
  'Total_Fines': ('Total fines', StatFormat.credits),
  'Bounties_Received': ('Bounties received', StatFormat.count),
  'Total_Bounties': ('Total bounties', StatFormat.credits),
  'Highest_Bounty': ('Highest bounty', StatFormat.credits),
  'Malware_Uploaded': ('Malware uploaded', StatFormat.count),
  'Settlements_State_Shutdown': ('Settlements shut down', StatFormat.count),
  'Production_Sabotage': ('Production sabotaged', StatFormat.count),
  'Production_Theft': ('Production stolen', StatFormat.count),
  'Total_Murders': ('Murders', StatFormat.count),
  'Citizens_Murdered': ('Citizens murdered', StatFormat.count),
  'Omnipol_Murdered': ('Omnipol murdered', StatFormat.count),
  'Guards_Murdered': ('Guards murdered', StatFormat.count),
  'Data_Stolen': ('Data stolen', StatFormat.count),
  'Goods_Stolen': ('Goods stolen', StatFormat.count),
  'Sample_Stolen': ('Samples stolen', StatFormat.count),
  'Total_Stolen': ('Items stolen', StatFormat.count),
  'Turrets_Destroyed': ('Turrets destroyed', StatFormat.count),
  'Turrets_Overloaded': ('Turrets overloaded', StatFormat.count),
  'Turrets_Total': ('Turrets taken down', StatFormat.count),
  'Value_Stolen_StateChange': ('Value stolen', StatFormat.credits),
  'Profiles_Cloned': ('Profiles cloned', StatFormat.count),
  // Smuggling
  'Black_Markets_Traded_With': ('Black markets traded with', StatFormat.count),
  'Black_Markets_Profits': ('Black market profits', StatFormat.credits),
  'Resources_Smuggled': ('Tons smuggled', StatFormat.count),
  'Average_Profit': ('Average profit', StatFormat.credits),
  'Highest_Single_Transaction': (
    'Highest single transaction',
    StatFormat.credits,
  ),
  // Trading
  'Markets_Traded_With': ('Markets traded with', StatFormat.count),
  'Market_Profits': ('Market profits', StatFormat.credits),
  'Resources_Traded': ('Tons traded', StatFormat.count),
  'Data_Sold': ('Data sold', StatFormat.count),
  'Goods_Sold': ('Goods sold', StatFormat.count),
  'Assets_Sold': ('Assets sold', StatFormat.count),
  // Mining
  'Mining_Profits': ('Mining profits', StatFormat.credits),
  'Quantity_Mined': ('Tons mined', StatFormat.count),
  'Materials_Collected': ('Materials collected', StatFormat.count),
  // Exploration
  'Systems_Visited': ('Systems visited', StatFormat.count),
  'Exploration_Profits': ('Exploration profits', StatFormat.credits),
  'Planets_Scanned_To_Level_2': ('Bodies scanned', StatFormat.count),
  'Planets_Scanned_To_Level_3': ('Bodies mapped', StatFormat.count),
  'Efficient_Scans': ('Efficient mappings', StatFormat.count),
  'Highest_Payout': ('Highest payout', StatFormat.credits),
  'Total_Hyperspace_Distance': ('Hyperspace distance', StatFormat.lightYears),
  'Total_Hyperspace_Jumps': ('Hyperspace jumps', StatFormat.count),
  'Greatest_Distance_From_Start': (
    'Greatest distance from start',
    StatFormat.lightYears,
  ),
  'Time_Played': ('Time played', StatFormat.duration),
  'OnFoot_Distance_Travelled': ('Distance on foot', StatFormat.metres),
  'Shuttle_Journeys': ('Shuttle journeys', StatFormat.count),
  'Shuttle_Distance_Travelled': ('Shuttle distance', StatFormat.lightYears),
  'Spent_On_Shuttles': ('Spent on shuttles', StatFormat.credits),
  'First_Footfalls': ('First footfalls', StatFormat.count),
  'Planet_Footfalls': ('Planet footfalls', StatFormat.count),
  'Settlements_Visited': ('Settlements visited', StatFormat.count),
  // Passengers
  'Passengers_Missions_Accepted': ('Missions accepted', StatFormat.count),
  'Passengers_Missions_Disgruntled': (
    'Passengers disgruntled',
    StatFormat.count,
  ),
  'Passengers_Missions_Bulk': ('Bulk passengers', StatFormat.count),
  'Passengers_Missions_VIP': ('VIP passengers', StatFormat.count),
  'Passengers_Missions_Delivered': ('Passengers delivered', StatFormat.count),
  'Passengers_Missions_Ejected': ('Passengers ejected', StatFormat.count),
  // Search_And_Rescue
  'SearchRescue_Traded': ('Items handed in', StatFormat.count),
  'SearchRescue_Profit': ('Search and rescue profit', StatFormat.credits),
  'SearchRescue_Count': ('Search and rescue handovers', StatFormat.count),
  'Salvage_Legal_POI': ('Legal salvage at signal sources', StatFormat.credits),
  'Salvage_Legal_Settlements': (
    'Legal salvage at settlements',
    StatFormat.credits,
  ),
  'Salvage_Illegal_POI': (
    'Illegal salvage at signal sources',
    StatFormat.credits,
  ),
  'Salvage_Illegal_Settlements': (
    'Illegal salvage at settlements',
    StatFormat.credits,
  ),
  'Maglocks_Opened': ('Maglocks opened', StatFormat.count),
  'Panels_Opened': ('Panels opened', StatFormat.count),
  'Settlements_State_FireOut': ('Settlement fires put out', StatFormat.count),
  'Settlements_State_Reboot': ('Settlements rebooted', StatFormat.count),
  // TG_ENCOUNTERS
  'TG_ENCOUNTER_KILLED': ('Thargoids killed', StatFormat.count),
  'TG_ENCOUNTER_IMPRINT': ('Thargoid imprints', StatFormat.count),
  'TG_ENCOUNTER_TOTAL': ('Thargoid encounters', StatFormat.count),
  'TG_ENCOUNTER_TOTAL_LAST_SYSTEM': ('Last encounter system', StatFormat.text),
  'TG_ENCOUNTER_TOTAL_LAST_TIMESTAMP': ('Last encounter', StatFormat.text),
  'TG_ENCOUNTER_TOTAL_LAST_SHIP': ('Last encounter ship', StatFormat.text),
  'TG_SCOUT_COUNT': ('Thargoid scouts killed', StatFormat.count),
  // Crafting
  'Count_Of_Used_Engineers': ('Engineers used', StatFormat.count),
  'Recipes_Generated': ('Modifications', StatFormat.count),
  'Recipes_Generated_Rank_1': ('Grade 1 modifications', StatFormat.count),
  'Recipes_Generated_Rank_2': ('Grade 2 modifications', StatFormat.count),
  'Recipes_Generated_Rank_3': ('Grade 3 modifications', StatFormat.count),
  'Recipes_Generated_Rank_4': ('Grade 4 modifications', StatFormat.count),
  'Recipes_Generated_Rank_5': ('Grade 5 modifications', StatFormat.count),
  'Suit_Mods_Applied': ('Suit modifications', StatFormat.count),
  'Weapon_Mods_Applied': ('Weapon modifications', StatFormat.count),
  'Suits_Upgraded': ('Suits upgraded', StatFormat.count),
  'Weapons_Upgraded': ('Weapons upgraded', StatFormat.count),
  'Suits_Upgraded_Full': ('Suits fully upgraded', StatFormat.count),
  'Weapons_Upgraded_Full': ('Weapons fully upgraded', StatFormat.count),
  'Suit_Mods_Applied_Full': ('Suits fully modified', StatFormat.count),
  'Weapon_Mods_Applied_Full': ('Weapons fully modified', StatFormat.count),
  // Crew
  'NpcCrew_TotalWages': ('Crew wages', StatFormat.credits),
  'NpcCrew_Hired': ('Crew hired', StatFormat.count),
  'NpcCrew_Fired': ('Crew fired', StatFormat.count),
  'NpcCrew_Died': ('Crew died', StatFormat.count),
  // Multicrew
  'Multicrew_Time_Total': ('Time in multicrew', StatFormat.duration),
  'Multicrew_Gunner_Time_Total': ('Time as gunner', StatFormat.duration),
  'Multicrew_Fighter_Time_Total': ('Time in fighters', StatFormat.duration),
  'Multicrew_Credits_Total': ('Multicrew credits', StatFormat.credits),
  'Multicrew_Fines_Total': ('Multicrew fines', StatFormat.credits),
  // Material_Trader_Stats
  'Trades_Completed': ('Trades completed', StatFormat.count),
  'Materials_Traded': ('Materials traded', StatFormat.count),
  'Encoded_Materials_Traded': ('Encoded materials traded', StatFormat.count),
  'Raw_Materials_Traded': ('Raw materials traded', StatFormat.count),
  'Grade_1_Materials_Traded': ('Grade 1 materials traded', StatFormat.count),
  'Grade_2_Materials_Traded': ('Grade 2 materials traded', StatFormat.count),
  'Grade_3_Materials_Traded': ('Grade 3 materials traded', StatFormat.count),
  'Grade_4_Materials_Traded': ('Grade 4 materials traded', StatFormat.count),
  'Grade_5_Materials_Traded': ('Grade 5 materials traded', StatFormat.count),
  'Assets_Traded_In': ('Assets traded in', StatFormat.count),
  'Assets_Traded_Out': ('Assets traded out', StatFormat.count),
  // CQC
  'CQC_Credits_Earned': ('CQC credits earned', StatFormat.credits),
  'CQC_Time_Played': ('CQC time played', StatFormat.duration),
  'CQC_KD': ('CQC kills per death', StatFormat.ratio),
  'CQC_Kills': ('CQC kills', StatFormat.count),
  'CQC_WL': ('CQC wins per loss', StatFormat.ratio),
  // Exobiology
  'Organic_Genus_Encountered': ('Genera encountered', StatFormat.count),
  'Organic_Species_Encountered': ('Species encountered', StatFormat.count),
  'Organic_Variant_Encountered': ('Variants encountered', StatFormat.count),
  'Organic_Data_Profits': ('Organic data profits', StatFormat.credits),
  'Organic_Data': ('Organic data sold', StatFormat.count),
  'First_Logged_Profits': ('First logged profits', StatFormat.credits),
  'First_Logged': ('First logged', StatFormat.count),
  'Organic_Systems': ('Systems with organics', StatFormat.count),
  'Organic_Planets': ('Planets with organics', StatFormat.count),
  'Organic_Genus': ('Genera analysed', StatFormat.count),
  'Organic_Species': ('Species analysed', StatFormat.count),
  // FLEETCARRIER
  'FLEETCARRIER_EXPORT_TOTAL': ('Commodities exported', StatFormat.count),
  'FLEETCARRIER_IMPORT_TOTAL': ('Commodities imported', StatFormat.count),
  'FLEETCARRIER_TRADEPROFIT_TOTAL': ('Trade profit', StatFormat.credits),
  'FLEETCARRIER_TRADESPEND_TOTAL': ('Trade spending', StatFormat.credits),
  'FLEETCARRIER_STOLENPROFIT_TOTAL': (
    'Stolen goods profit',
    StatFormat.credits,
  ),
  'FLEETCARRIER_STOLENSPEND_TOTAL': (
    'Stolen goods spending',
    StatFormat.credits,
  ),
  'FLEETCARRIER_TOTAL_JUMPS': ('Carrier jumps', StatFormat.count),
  'FLEETCARRIER_DISTANCE_TRAVELLED': (
    'Carrier distance',
    StatFormat.lightYears,
  ),
  'FLEETCARRIER_SHIPYARD_SOLD': ('Ships sold', StatFormat.count),
  'FLEETCARRIER_SHIPYARD_PROFIT': ('Shipyard profit', StatFormat.credits),
  'FLEETCARRIER_OUTFITTING_SOLD': ('Modules sold', StatFormat.count),
  'FLEETCARRIER_OUTFITTING_PROFIT': ('Outfitting profit', StatFormat.credits),
  'FLEETCARRIER_REARM_TOTAL': ('Ships rearmed', StatFormat.count),
  'FLEETCARRIER_REFUEL_TOTAL': ('Fuel sold', StatFormat.count),
  'FLEETCARRIER_REFUEL_PROFIT': ('Refuel profit', StatFormat.credits),
  'FLEETCARRIER_REPAIRS_TOTAL': ('Ships repaired', StatFormat.count),
  'FLEETCARRIER_VOUCHERS_REDEEMED': ('Vouchers redeemed', StatFormat.count),
  'FLEETCARRIER_VOUCHERS_PROFIT': ('Voucher profit', StatFormat.credits),
};

/// One statistic, ready to show.
typedef Statistic = ({String key, String label, String value});

/// The statistics of the category [values] of a `Statistics` event, labelled
/// and formatted for the language of the app. Nested values are left out.
List<Statistic> statisticsOf(final Map<dynamic, dynamic> values) => [
  for (final entry in values.entries)
    if (entry.key is String && (entry.value is num || entry.value is String))
      (
        key: entry.key as String,
        label: statisticLabel(entry.key as String),
        value: formatStatistic(entry.key as String, entry.value),
      ),
];

/// The title of the category [key] of statistics in the language of the app.
String statisticCategoryTitle(final String key) {
  final title = statisticCategories[key];
  return title != null ? tr(title) : key.replaceAll('_', ' ');
}

/// The label of the statistic [key] in the language of the app.
String statisticLabel(final String key) {
  final label = statisticLabels[key]?.$1;
  if (label != null) return tr(label);
  // Unknown to E.D.N.A. (yet): its key, readable.
  return key.replaceAll('_', ' ');
}

/// [value] of the statistic [key], formatted.
String formatStatistic(final String key, final Object? value) {
  if (value is! num) return '$value';
  return switch (statisticLabels[key]?.$2 ?? StatFormat.count) {
    StatFormat.credits => formatCredits(value.round()),
    StatFormat.duration => formatDuration(Duration(seconds: value.round())),
    StatFormat.lightYears => tr('{distance} ly', {
      'distance': formatNumber(value.round()),
    }),
    StatFormat.metres =>
      value >= 1000
          ? tr('{distance} km', {
              'distance': formatNumber((value / 1000).round()),
            })
          : tr('{distance} m', {'distance': value.round()}),
    StatFormat.ratio => value.toStringAsFixed(2),
    StatFormat.count || StatFormat.text =>
      value is int || value == value.roundToDouble()
          ? formatNumber(value.round())
          : value.toStringAsFixed(2),
  };
}

/// 1234567 as `1,234,567` (`1.234.567` in German).
String formatNumber(final int value) {
  final separator = TrLocale.language == 'de' ? '.' : ',';
  final digits = value.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => separator,
  );
  return value < 0 ? '-$digits' : digits;
}

/// 1234567 as `1,234,567 CR`.
String formatCredits(final int credits) =>
    tr('{amount} CR', {'amount': formatNumber(credits)});

/// A duration as days, hours and minutes, e.g. `3d 4h 12m`.
String formatDuration(final Duration duration) {
  final days = duration.inDays;
  final hours = duration.inHours % 24;
  final minutes = duration.inMinutes % 60;
  if (days > 0) {
    return tr('{days}d {hours}h {minutes}m', {
      'days': formatNumber(days),
      'hours': hours,
      'minutes': minutes,
    });
  }
  return tr('{hours}h {minutes}m', {'hours': hours, 'minutes': minutes});
}
