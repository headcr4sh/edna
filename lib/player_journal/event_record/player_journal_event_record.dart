import 'dart:convert';

import 'package:edna/player_journal/journal_format.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

export './journal_fields.dart';
export './journal_values.dart';
export './player_journal_generic_event_record.dart';
export './player_journal_load_game_event_record.dart';
export './player_journal_reputation_event_record.dart';
export './player_journal_promotion_event_record.dart';
export './player_journal_powerplay_event_record.dart';
export './player_journal_squadron_startup_event_record.dart';
export './player_journal_loadout_event_record.dart';
export './player_journal_shipyard_swap_event_record.dart';
export './player_journal_missions_event_record.dart';
export './player_journal_mission_accepted_event_record.dart';
export './player_journal_mission_completed_event_record.dart';
export './player_journal_mission_failed_event_record.dart';
export './player_journal_mission_abandoned_event_record.dart';
export './player_journal_bounty_event_record.dart';
export './player_journal_commit_crime_event_record.dart';
export './player_journal_nav_route_event_record.dart';
export './player_journal_market_buy_event_record.dart';
export './player_journal_market_sell_event_record.dart';
export './player_journal_material_collected_event_record.dart';
export './player_journal_materials_event_record.dart';
export './player_journal_f_s_d_target_event_record.dart';
export './player_journal_start_jump_event_record.dart';
export './player_journal_supercruise_entry_event_record.dart';
export './player_journal_supercruise_exit_event_record.dart';
export './player_journal_approach_body_event_record.dart';
export './player_journal_touchdown_event_record.dart';
export './player_journal_liftoff_event_record.dart';
export './player_journal_died_event_record.dart';
export './player_journal_resurrect_event_record.dart';
export './player_journal_interdicted_event_record.dart';
export './player_journal_hull_damage_event_record.dart';
export './player_journal_shield_state_event_record.dart';
export './player_journal_fuel_scoop_event_record.dart';
export './player_journal_refuel_all_event_record.dart';
export './player_journal_repair_event_record.dart';
export './player_journal_backpack_event_record.dart';
export './player_journal_backpack_materials_event_record.dart';
export './player_journal_carrier_name_change_event_record.dart';
export './player_journal_carrier_stats_event_record.dart';
export './player_journal_docked_event_record.dart';
export './player_journal_engineer_craft_event_record.dart';
export './player_journal_engineer_progress_event_record.dart';
export './player_journal_f_s_d_jump_event_record.dart';
export './player_journal_location_event_record.dart';
export './player_journal_market_event_record.dart';
export './player_journal_scan_event_record.dart';
export './player_journal_statistics_event_record.dart';
export './player_journal_synthesis_event_record.dart';
export './player_journal_carrier_jump_event_record.dart';
export './player_journal_commander_event_record.dart';
export './player_journal_continued_event_record.dart';
export './player_journal_fileheader_event_record.dart';
export './player_journal_music_event_record.dart';
export './player_journal_rank_event_record.dart';
export './player_journal_progress_event_record.dart';
export './player_journal_shutdown_event_record.dart';
export './player_journal_unknown_event_record.dart';

/// Where a line of the journal ends: its file, and how many bytes of it are
/// read then.
typedef JournalPosition = ({String path, int end});

abstract class PlayerJournalEventRecord {
  final DateTime _timestamp;
  DateTime get timestamp => _timestamp;

  final PlayerJournalEventType _event;
  PlayerJournalEventType get event => _event;

  PlayerJournalEventRecord({required this._timestamp, required this._event});
  Map<String, dynamic> _rawJson = const {};

  /// The journal line this record was read from, unchanged. Most consumers
  /// read it rather than the typed getters, and it is what is sent to clients.
  Map<String, dynamic> get rawJson => _rawJson;

  /// The catalogue entry of this event, `null` for an event E.D.N.A. does not
  /// know, see [isKnown].
  JournalEventDefinition? get definition => journalEventDefinition(_event);

  /// Whether the event is in the `journalEventCatalogue`. Records of unknown
  /// events are [PlayerJournalUnknownEventRecord]s.
  bool get isKnown => definition != null;

  /// The area of the game the event belongs to, `null` for unknown events.
  JournalEventCategory? get eventCategory => definition?.category;

  /// The content of the companion file this event announces (e.g.
  /// `Market.json` for `Market`), read when the event arrived; `null` for
  /// events which announce no file and whenever the file did not belong to this
  /// event, e.g. because it was replayed from an old journal. See
  /// `CompanionFiles`. Kept apart from [rawJson], which stays the journal line.
  /// Only the source reading the journal sets it.
  Map<String, dynamic>? companion;

  /// Whether this is the last event the source had to catch up on when it
  /// started: the journal written before E.D.N.A. started has been read up
  /// to its end, what follows happens now. Only the source reading the
  /// journal sets it, see `LocalPlayerJournalEventRecordSource`.
  bool endsReplay = false;

  /// Whether this event was written before E.D.N.A. started and is only
  /// caught up on: it is history, not news. Nothing that asks or tells
  /// another service is done for it (see `AGENTS.md`, "Don't bully"). Only
  /// the source reading the journal sets it.
  bool replayed = false;

  /// Where the line of this event ends. Only the source reading the journal
  /// sets it.
  JournalPosition? position;

  /// Safe typed access to the fields of [rawJson], see [JournalFields].
  JournalFields get fields => JournalFields(_rawJson);

  /// The text in field [key], `null` if missing or not text.
  String? string(final String key) => fields.string(key);

  /// The whole number in field [key], `null` if missing or not a number.
  int? integer(final String key) => fields.integer(key);

  /// The number in field [key], `null` if missing or not a number.
  double? decimal(final String key) => fields.decimal(key);

  /// The truth value in field [key], `null` if missing or not a truth value.
  bool? boolean(final String key) => fields.boolean(key);

  /// The list in field [key], `null` if missing or not a list.
  List<dynamic>? list(final String key) => fields.list(key);

  /// The JSON object in field [key], `null` if missing or not an object.
  Map<String, dynamic>? map(final String key) => fields.map(key);

  /// Field [key] as the player sees it: `[key]_Localised` if the game wrote
  /// one, the raw value otherwise.
  String? localised(final String key) => fields.localised(key);

  static PlayerJournalEventRecord _createFromJson(
    final Map<String, dynamic> json,
  ) {
    final timestamp = DateTime.parse(json['timestamp'] as String);
    final PlayerJournalEventType event = json['event'] as String;
    switch (event) {
      case PlayerJournalCommanderEventRecord.type:
        final String fid = json['FID'] as String;
        final String name = json['Name'] as String;
        return PlayerJournalCommanderEventRecord(
          timestamp: timestamp,
          fid: fid,
          name: name,
        );
      case PlayerJournalContinuedEventRecord.type:
        final part = json['Part'] as int;
        return PlayerJournalContinuedEventRecord(
          timestamp: timestamp,
          part: part,
        );
      case PlayerJournalFileheaderEventRecord.type:
        // Every journal starts with it: it must not fail on an odd field.
        final f = JournalFields(json);
        final part = f.integer('part') ?? 1;
        final language = f.string('language') ?? '';
        final gameVersion = f.string('gameversion') ?? '';
        final build = (f.string('build') ?? '').trim();
        // Judged here, as it is read: the lines after it are parsed before
        // anything takes the record, and their warnings depend on it.
        judgeFormat(gameVersion);
        return PlayerJournalFileheaderEventRecord(
          timestamp: timestamp,
          part: part,
          language: language,
          gameVersion: gameVersion,
          build: build,
        );
      case PlayerJournalMusicEventRecord.type:
        final musicTrack = json['MusicTrack'] as String;
        return PlayerJournalMusicEventRecord(
          timestamp: timestamp,
          musicTrack: musicTrack,
        );
      case PlayerJournalRankEventRecord.type:
        final combat = json['Combat'] as int;
        final trade = json['Trade'] as int;
        final explore = json['Explore'] as int;
        final empire = json['Empire'] as int;
        final federation = json['Federation'] as int;
        final cqc = json['CQC'] as int;
        return PlayerJournalRankEventRecord(
          timestamp: timestamp,
          combat: combat,
          trade: trade,
          explore: explore,
          empire: empire,
          federation: federation,
          cqc: cqc,
          soldier: JournalFields(json).integer('Soldier'),
          exobiologist: JournalFields(json).integer('Exobiologist'),
        );
      case PlayerJournalProgressEventRecord.type:
        final combat = json['Combat'] as int;
        final trade = json['Trade'] as int;
        final explore = json['Explore'] as int;
        final empire = json['Empire'] as int;
        final federation = json['Federation'] as int;
        final cqc = json['CQC'] as int;
        return PlayerJournalProgressEventRecord(
          timestamp: timestamp,
          combat: combat,
          trade: trade,
          explore: explore,
          empire: empire,
          federation: federation,
          cqc: cqc,
          soldier: JournalFields(json).integer('Soldier'),
          exobiologist: JournalFields(json).integer('Exobiologist'),
        );
      case PlayerJournalShutdownEventRecord.type:
        return PlayerJournalShutdownEventRecord(timestamp: timestamp);
      case PlayerJournalBackpackEventRecord.type:
        return PlayerJournalBackpackEventRecord(timestamp: timestamp);

      case PlayerJournalBackpackMaterialsEventRecord.type:
        final items = json['Items'] as List<dynamic>?;
        final components = json['Components'] as List<dynamic>?;
        final consumables = json['Consumables'] as List<dynamic>?;
        final data = json['Data'] as List<dynamic>?;
        return PlayerJournalBackpackMaterialsEventRecord(
          timestamp: timestamp,
          items: items,
          components: components,
          consumables: consumables,
          data: data,
        );

      case PlayerJournalCarrierNameChangeEventRecord.type:
        final carrierid = json['CarrierID'] as int?;
        final name = json['Name'] as String?;
        final callsign = json['Callsign'] as String?;
        return PlayerJournalCarrierNameChangeEventRecord(
          timestamp: timestamp,
          carrierid: carrierid,
          name: name,
          callsign: callsign,
        );

      case PlayerJournalCarrierStatsEventRecord.type:
        final carrierid = json['CarrierID'] as int?;
        final callsign = json['Callsign'] as String?;
        final name = json['Name'] as String?;
        final dockingaccess = json['DockingAccess'] as String?;
        final allownotorious = json['AllowNotorious'] as bool?;
        final fuellevel = json['FuelLevel'] as int?;
        final jumprangecurr = (json['JumpRangeCurr'] as num?)?.toDouble();
        final jumprangemax = (json['JumpRangeMax'] as num?)?.toDouble();
        final pendingdecommission = json['PendingDecommission'] as bool?;
        final spaceusage = json['SpaceUsage'] as Map<String, dynamic>?;
        final finance = json['Finance'] as Map<String, dynamic>?;
        final crew = json['Crew'] as List<dynamic>?;
        final shippacks = json['ShipPacks'] as List<dynamic>?;
        final modulepacks = json['ModulePacks'] as List<dynamic>?;
        return PlayerJournalCarrierStatsEventRecord(
          timestamp: timestamp,
          carrierid: carrierid,
          callsign: callsign,
          name: name,
          dockingaccess: dockingaccess,
          allownotorious: allownotorious,
          fuellevel: fuellevel,
          jumprangecurr: jumprangecurr,
          jumprangemax: jumprangemax,
          pendingdecommission: pendingdecommission,
          spaceusage: spaceusage,
          finance: finance,
          crew: crew,
          shippacks: shippacks,
          modulepacks: modulepacks,
        );

      case PlayerJournalDockedEventRecord.type:
        final f = JournalFields(json);
        final stationname = f.string('StationName');
        final stationtype = f.string('StationType');
        final starsystem = f.string('StarSystem');
        final faction =
            f.string('Faction') ??
            _factionName(json['StationFaction']) ??
            _factionName(json['SystemFaction']);
        final factionstate =
            f.string('FactionState') ??
            _factionState(json['StationFaction']) ??
            _factionState(json['SystemFaction']);
        final allegiance = f.string('Allegiance');
        final economy = f.string('Economy');
        final economyLocalised = f.string('Economy_Localised');
        final government = f.string('Government');
        final governmentLocalised = f.string('Government_Localised');
        final security = f.string('Security');
        final securityLocalised = f.string('Security_Localised');
        final systemAddress = f.integer('SystemAddress');
        final marketid = f.integer('MarketID');
        final stationfaction = _factionName(json['StationFaction']);
        final stationgovernment = f.string('StationGovernment');
        final stationgovernmentLocalised = f.string(
          'StationGovernment_Localised',
        );
        final stationservices = f.list('StationServices');
        final stationeconomy = f.string('StationEconomy');
        final stationeconomyLocalised = f.string('StationEconomy_Localised');
        final stationeconomies = f.list('StationEconomies');
        final distfromstarls = f.decimal('DistFromStarLS');
        return PlayerJournalDockedEventRecord(
          timestamp: timestamp,
          stationname: stationname,
          stationtype: stationtype,
          starsystem: starsystem,
          faction: faction,
          factionstate: factionstate,
          allegiance: allegiance,
          economy: economy,
          economyLocalised: economyLocalised,
          government: government,
          governmentLocalised: governmentLocalised,
          security: security,
          securityLocalised: securityLocalised,
          systemAddress: systemAddress,
          marketid: marketid,
          stationfaction: stationfaction,
          stationgovernment: stationgovernment,
          stationgovernmentLocalised: stationgovernmentLocalised,
          stationservices: stationservices,
          stationeconomy: stationeconomy,
          stationeconomyLocalised: stationeconomyLocalised,
          stationeconomies: stationeconomies,
          distfromstarls: distfromstarls,
        );

      case PlayerJournalEngineerCraftEventRecord.type:
        final engineer = json['Engineer'] as String?;
        final blueprint = json['Blueprint'] as String?;
        final level = json['Level'] as int?;
        final ingredients = _counts(json['Ingredients']);
        return PlayerJournalEngineerCraftEventRecord(
          timestamp: timestamp,
          engineer: engineer,
          blueprint: blueprint,
          level: level,
          ingredients: ingredients,
        );

      case PlayerJournalEngineerProgressEventRecord.type:
        final engineer = json['Engineer'] as String?;
        final progress = json['Progress'] as String?;
        final engineerid = json['EngineerID'] as int?;
        final rank = json['Rank'] as int?;
        final engineers = json['Engineers'] as List<dynamic>?;
        return PlayerJournalEngineerProgressEventRecord(
          timestamp: timestamp,
          engineer: engineer,
          progress: progress,
          engineerid: engineerid,
          rank: rank,
          engineers: engineers,
        );

      case PlayerJournalFSDJumpEventRecord.type:
        final f = JournalFields(json);
        final starsystem = f.string('StarSystem');
        final starpos = f.list('StarPos');
        final allegiance = f.string('Allegiance');
        final economy = f.string('Economy');
        final economyLocalised = f.string('Economy_Localised');
        final government = f.string('Government');
        final governmentLocalised = f.string('Government_Localised');
        final security = f.string('Security');
        final securityLocalised = f.string('Security_Localised');
        final jumpdist = f.decimal('JumpDist');
        final fuelused = f.decimal('FuelUsed');
        final fuellevel = f.decimal('FuelLevel');
        final faction =
            f.string('Faction') ??
            _factionName(json['StationFaction']) ??
            _factionName(json['SystemFaction']);
        final factionstate =
            f.string('FactionState') ??
            _factionState(json['StationFaction']) ??
            _factionState(json['SystemFaction']);
        final systemAddress = f.integer('SystemAddress');
        final systemallegiance = f.string('SystemAllegiance');
        final systemeconomy = f.string('SystemEconomy');
        final systemeconomyLocalised = f.string('SystemEconomy_Localised');
        final systemsecondeconomy = f.string('SystemSecondEconomy');
        final systemsecondeconomyLocalised = f.string(
          'SystemSecondEconomy_Localised',
        );
        final systemgovernment = f.string('SystemGovernment');
        final systemgovernmentLocalised = f.string(
          'SystemGovernment_Localised',
        );
        final systemsecurity = f.string('SystemSecurity');
        final systemsecurityLocalised = f.string('SystemSecurity_Localised');
        final population = f.integer('Population');
        final factions = f.list('Factions');
        final systemfaction = _factionName(json['SystemFaction']);
        return PlayerJournalFSDJumpEventRecord(
          timestamp: timestamp,
          starsystem: starsystem,
          starpos: starpos,
          allegiance: allegiance,
          economy: economy,
          economyLocalised: economyLocalised,
          government: government,
          governmentLocalised: governmentLocalised,
          security: security,
          securityLocalised: securityLocalised,
          jumpdist: jumpdist,
          fuelused: fuelused,
          fuellevel: fuellevel,
          faction: faction,
          factionstate: factionstate,
          systemAddress: systemAddress,
          systemallegiance: systemallegiance,
          systemeconomy: systemeconomy,
          systemeconomyLocalised: systemeconomyLocalised,
          systemsecondeconomy: systemsecondeconomy,
          systemsecondeconomyLocalised: systemsecondeconomyLocalised,
          systemgovernment: systemgovernment,
          systemgovernmentLocalised: systemgovernmentLocalised,
          systemsecurity: systemsecurity,
          systemsecurityLocalised: systemsecurityLocalised,
          population: population,
          factions: factions,
          systemfaction: systemfaction,
        );

      case PlayerJournalLocationEventRecord.type:
        final f = JournalFields(json);
        final docked = f.boolean('Docked');
        final stationname = f.string('StationName');
        final stationtype = f.string('StationType');
        final starsystem = f.string('StarSystem');
        final starpos = f.list('StarPos');
        final allegiance = f.string('Allegiance');
        final economy = f.string('Economy');
        final economyLocalised = f.string('Economy_Localised');
        final government = f.string('Government');
        final governmentLocalised = f.string('Government_Localised');
        final security = f.string('Security');
        final securityLocalised = f.string('Security_Localised');
        final body = f.string('Body');
        final bodytype = f.string('BodyType');
        final faction =
            f.string('Faction') ??
            _factionName(json['StationFaction']) ??
            _factionName(json['SystemFaction']);
        final factionstate =
            f.string('FactionState') ??
            _factionState(json['StationFaction']) ??
            _factionState(json['SystemFaction']);
        final marketid = f.integer('MarketID');
        final stationfaction = _factionName(json['StationFaction']);
        final stationgovernment = f.string('StationGovernment');
        final stationgovernmentLocalised = f.string(
          'StationGovernment_Localised',
        );
        final stationservices = f.list('StationServices');
        final stationeconomy = f.string('StationEconomy');
        final stationeconomyLocalised = f.string('StationEconomy_Localised');
        final stationeconomies = f.list('StationEconomies');
        final systemAddress = f.integer('SystemAddress');
        final systemallegiance = f.string('SystemAllegiance');
        final systemeconomy = f.string('SystemEconomy');
        final systemeconomyLocalised = f.string('SystemEconomy_Localised');
        final systemsecondeconomy = f.string('SystemSecondEconomy');
        final systemsecondeconomyLocalised = f.string(
          'SystemSecondEconomy_Localised',
        );
        final systemgovernment = f.string('SystemGovernment');
        final systemgovernmentLocalised = f.string(
          'SystemGovernment_Localised',
        );
        final systemsecurity = f.string('SystemSecurity');
        final systemsecurityLocalised = f.string('SystemSecurity_Localised');
        final population = f.integer('Population');
        final bodyId = f.integer('BodyID');
        final factions = f.list('Factions');
        final systemfaction = _factionName(json['SystemFaction']);
        return PlayerJournalLocationEventRecord(
          timestamp: timestamp,
          docked: docked,
          stationname: stationname,
          stationtype: stationtype,
          starsystem: starsystem,
          starpos: starpos,
          allegiance: allegiance,
          economy: economy,
          economyLocalised: economyLocalised,
          government: government,
          governmentLocalised: governmentLocalised,
          security: security,
          securityLocalised: securityLocalised,
          body: body,
          bodytype: bodytype,
          faction: faction,
          factionstate: factionstate,
          marketid: marketid,
          stationfaction: stationfaction,
          stationgovernment: stationgovernment,
          stationgovernmentLocalised: stationgovernmentLocalised,
          stationservices: stationservices,
          stationeconomy: stationeconomy,
          stationeconomyLocalised: stationeconomyLocalised,
          stationeconomies: stationeconomies,
          systemAddress: systemAddress,
          systemallegiance: systemallegiance,
          systemeconomy: systemeconomy,
          systemeconomyLocalised: systemeconomyLocalised,
          systemsecondeconomy: systemsecondeconomy,
          systemsecondeconomyLocalised: systemsecondeconomyLocalised,
          systemgovernment: systemgovernment,
          systemgovernmentLocalised: systemgovernmentLocalised,
          systemsecurity: systemsecurity,
          systemsecurityLocalised: systemsecurityLocalised,
          population: population,
          bodyId: bodyId,
          factions: factions,
          systemfaction: systemfaction,
        );

      case PlayerJournalMarketEventRecord.type:
        final marketid = json['MarketID'] as int?;
        final stationname = json['StationName'] as String?;
        final stationtype = json['StationType'] as String?;
        final starsystem = json['StarSystem'] as String?;
        return PlayerJournalMarketEventRecord(
          timestamp: timestamp,
          marketid: marketid,
          stationname: stationname,
          stationtype: stationtype,
          starsystem: starsystem,
        );

      case PlayerJournalScanEventRecord.type:
        final bodyname = json['BodyName'] as String?;
        final distancefromarrivalls = (json['DistanceFromArrivalLS'] as num?)
            ?.toDouble();
        final tidallock = json['TidalLock'] as bool?;
        final terraformstate = json['TerraformState'] as String?;
        final planetclass = json['PlanetClass'] as String?;
        final atmosphere = json['Atmosphere'] as String?;
        final atmospheretype = json['AtmosphereType'] as String?;
        final volcanism = json['Volcanism'] as String?;
        final massem = (json['MassEM'] as num?)?.toDouble();
        final radius = (json['Radius'] as num?)?.toDouble();
        final surfacegravity = (json['SurfaceGravity'] as num?)?.toDouble();
        final surfacetemperature = (json['SurfaceTemperature'] as num?)
            ?.toDouble();
        final surfacepressure = (json['SurfacePressure'] as num?)?.toDouble();
        final landable = json['Landable'] as bool?;
        // Keep the original name-to-percentage lookup for both journal formats.
        final materials = switch (json['Materials']) {
          final Map<String, dynamic> legacy => legacy,
          final List<Object?> entries => <String, dynamic>{
            for (final entry in entries)
              if (entry case {
                'Name': final String name,
                'Percent': final num percent,
              })
                name: percent,
          },
          _ => null,
        };
        final semimajoraxis = (json['SemiMajorAxis'] as num?)?.toDouble();
        final eccentricity = (json['Eccentricity'] as num?)?.toDouble();
        final orbitalinclination = (json['OrbitalInclination'] as num?)
            ?.toDouble();
        final periapsis = (json['Periapsis'] as num?)?.toDouble();
        final orbitalperiod = (json['OrbitalPeriod'] as num?)?.toDouble();
        final rotationperiod = (json['RotationPeriod'] as num?)?.toDouble();
        return PlayerJournalScanEventRecord(
          timestamp: timestamp,
          bodyname: bodyname,
          distancefromarrivalls: distancefromarrivalls,
          tidallock: tidallock,
          terraformstate: terraformstate,
          planetclass: planetclass,
          atmosphere: atmosphere,
          atmospheretype: atmospheretype,
          volcanism: volcanism,
          massem: massem,
          radius: radius,
          surfacegravity: surfacegravity,
          surfacetemperature: surfacetemperature,
          surfacepressure: surfacepressure,
          landable: landable,
          materials: materials,
          semimajoraxis: semimajoraxis,
          eccentricity: eccentricity,
          orbitalinclination: orbitalinclination,
          periapsis: periapsis,
          orbitalperiod: orbitalperiod,
          rotationperiod: rotationperiod,
        );

      case PlayerJournalStatisticsEventRecord.type:
        final bankAccount = json['Bank_Account'] as Map<String, dynamic>?;
        final combat = json['Combat'] as Map<String, dynamic>?;
        final crime = json['Crime'] as Map<String, dynamic>?;
        final smuggling = json['Smuggling'] as Map<String, dynamic>?;
        final trading = json['Trading'] as Map<String, dynamic>?;
        final mining = json['Mining'] as Map<String, dynamic>?;
        final exploration = json['Exploration'] as Map<String, dynamic>?;
        final passengers = json['Passengers'] as Map<String, dynamic>?;
        final searchAndRescue =
            json['Search_And_Rescue'] as Map<String, dynamic>?;
        final tgEncounters = json['TG_ENCOUNTERS'] as Map<String, dynamic>?;
        final crafting = json['Crafting'] as Map<String, dynamic>?;
        final crew = json['Crew'] as Map<String, dynamic>?;
        final multicrew = json['Multicrew'] as Map<String, dynamic>?;
        final materialTraderStats =
            json['Material_Trader_Stats'] as Map<String, dynamic>?;
        final cqc = json['CQC'] as Map<String, dynamic>?;
        final fleetcarrier = json['FLEETCARRIER'] as Map<String, dynamic>?;
        return PlayerJournalStatisticsEventRecord(
          timestamp: timestamp,
          bankAccount: bankAccount,
          combat: combat,
          crime: crime,
          smuggling: smuggling,
          trading: trading,
          mining: mining,
          exploration: exploration,
          passengers: passengers,
          searchAndRescue: searchAndRescue,
          tgEncounters: tgEncounters,
          crafting: crafting,
          crew: crew,
          multicrew: multicrew,
          materialTraderStats: materialTraderStats,
          cqc: cqc,
          fleetcarrier: fleetcarrier,
        );

      case PlayerJournalSynthesisEventRecord.type:
        final name = json['Name'] as String?;
        final materials = _counts(json['Materials']);
        return PlayerJournalSynthesisEventRecord(
          timestamp: timestamp,
          name: name,
          materials: materials,
        );

      case PlayerJournalCarrierJumpEventRecord.type:
        final docked = json['Docked'] as bool?;
        final stationname = json['StationName'] as String?;
        final stationtype = json['StationType'] as String?;
        final marketid = json['MarketID'] as int?;
        final stationfaction = json['StationFaction'] as Map<String, dynamic>?;
        final stationgovernment = json['StationGovernment'] as String?;
        final stationgovernmentLocalised =
            json['StationGovernment_Localised'] as String?;
        final stationservices = json['StationServices'] as List<dynamic>?;
        final stationeconomy = json['StationEconomy'] as String?;
        final stationeconomyLocalised =
            json['StationEconomy_Localised'] as String?;
        final stationeconomies = json['StationEconomies'] as List<dynamic>?;
        final taxi = json['Taxi'] as bool?;
        final multicrew = json['Multicrew'] as bool?;
        final starsystem = json['StarSystem'] as String?;
        final systemAddress = json['SystemAddress'] as int?;
        final starpos = json['StarPos'] as List<dynamic>?;
        final systemallegiance = json['SystemAllegiance'] as String?;
        final systemeconomy = json['SystemEconomy'] as String?;
        final systemeconomyLocalised =
            json['SystemEconomy_Localised'] as String?;
        final systemsecondeconomy = json['SystemSecondEconomy'] as String?;
        final systemsecondeconomyLocalised =
            json['SystemSecondEconomy_Localised'] as String?;
        final systemgovernment = json['SystemGovernment'] as String?;
        final systemgovernmentLocalised =
            json['SystemGovernment_Localised'] as String?;
        final systemsecurity = json['SystemSecurity'] as String?;
        final systemsecurityLocalised =
            json['SystemSecurity_Localised'] as String?;
        final population = json['Population'] as int?;
        final body = json['Body'] as String?;
        final bodyId = json['BodyID'] as int?;
        final bodytype = json['BodyType'] as String?;
        final controllingpower = json['ControllingPower'] as String?;
        final powers = json['Powers'] as List<dynamic>?;
        final powerplaystate = json['PowerplayState'] as String?;
        final powerplaystatecontrolprogress =
            (json['PowerplayStateControlProgress'] as num?)?.toDouble();
        final powerplaystatereinforcement =
            json['PowerplayStateReinforcement'] as int?;
        final powerplaystateundermining =
            json['PowerplayStateUndermining'] as int?;
        final factions = json['Factions'] as List<dynamic>?;
        final systemfaction = json['SystemFaction'] as Map<String, dynamic>?;
        return PlayerJournalCarrierJumpEventRecord(
          timestamp: timestamp,
          docked: docked,
          stationname: stationname,
          stationtype: stationtype,
          marketid: marketid,
          stationfaction: stationfaction,
          stationgovernment: stationgovernment,
          stationgovernmentLocalised: stationgovernmentLocalised,
          stationservices: stationservices,
          stationeconomy: stationeconomy,
          stationeconomyLocalised: stationeconomyLocalised,
          stationeconomies: stationeconomies,
          taxi: taxi,
          multicrew: multicrew,
          starsystem: starsystem,
          systemAddress: systemAddress,
          starpos: starpos,
          systemallegiance: systemallegiance,
          systemeconomy: systemeconomy,
          systemeconomyLocalised: systemeconomyLocalised,
          systemsecondeconomy: systemsecondeconomy,
          systemsecondeconomyLocalised: systemsecondeconomyLocalised,
          systemgovernment: systemgovernment,
          systemgovernmentLocalised: systemgovernmentLocalised,
          systemsecurity: systemsecurity,
          systemsecurityLocalised: systemsecurityLocalised,
          population: population,
          body: body,
          bodyId: bodyId,
          bodytype: bodytype,
          controllingpower: controllingpower,
          powers: powers,
          powerplaystate: powerplaystate,
          powerplaystatecontrolprogress: powerplaystatecontrolprogress,
          powerplaystatereinforcement: powerplaystatereinforcement,
          powerplaystateundermining: powerplaystateundermining,
          factions: factions,
          systemfaction: systemfaction,
        );

      case PlayerJournalLoadGameEventRecord.type:
        return PlayerJournalLoadGameEventRecord.fromJson(timestamp, json);
      case PlayerJournalReputationEventRecord.type:
        return PlayerJournalReputationEventRecord.fromJson(timestamp, json);
      case PlayerJournalPromotionEventRecord.type:
        return PlayerJournalPromotionEventRecord.fromJson(timestamp, json);
      case PlayerJournalPowerplayEventRecord.type:
        return PlayerJournalPowerplayEventRecord.fromJson(timestamp, json);
      case PlayerJournalSquadronStartupEventRecord.type:
        return PlayerJournalSquadronStartupEventRecord.fromJson(
          timestamp,
          json,
        );
      case PlayerJournalLoadoutEventRecord.type:
        return PlayerJournalLoadoutEventRecord.fromJson(timestamp, json);
      case PlayerJournalShipyardSwapEventRecord.type:
        return PlayerJournalShipyardSwapEventRecord.fromJson(timestamp, json);
      case PlayerJournalMissionsEventRecord.type:
        return PlayerJournalMissionsEventRecord.fromJson(timestamp, json);
      case PlayerJournalMissionAcceptedEventRecord.type:
        return PlayerJournalMissionAcceptedEventRecord.fromJson(
          timestamp,
          json,
        );
      case PlayerJournalMissionCompletedEventRecord.type:
        return PlayerJournalMissionCompletedEventRecord.fromJson(
          timestamp,
          json,
        );
      case PlayerJournalMissionFailedEventRecord.type:
        return PlayerJournalMissionFailedEventRecord.fromJson(timestamp, json);
      case PlayerJournalMissionAbandonedEventRecord.type:
        return PlayerJournalMissionAbandonedEventRecord.fromJson(
          timestamp,
          json,
        );
      case PlayerJournalBountyEventRecord.type:
        return PlayerJournalBountyEventRecord.fromJson(timestamp, json);
      case PlayerJournalCommitCrimeEventRecord.type:
        return PlayerJournalCommitCrimeEventRecord.fromJson(timestamp, json);
      case PlayerJournalNavRouteEventRecord.type:
        return PlayerJournalNavRouteEventRecord.fromJson(timestamp, json);
      case PlayerJournalMarketBuyEventRecord.type:
        return PlayerJournalMarketBuyEventRecord.fromJson(timestamp, json);
      case PlayerJournalMarketSellEventRecord.type:
        return PlayerJournalMarketSellEventRecord.fromJson(timestamp, json);
      case PlayerJournalMaterialCollectedEventRecord.type:
        return PlayerJournalMaterialCollectedEventRecord.fromJson(
          timestamp,
          json,
        );
      case PlayerJournalMaterialsEventRecord.type:
        return PlayerJournalMaterialsEventRecord.fromJson(timestamp, json);
      case PlayerJournalFSDTargetEventRecord.type:
        return PlayerJournalFSDTargetEventRecord.fromJson(timestamp, json);
      case PlayerJournalStartJumpEventRecord.type:
        return PlayerJournalStartJumpEventRecord.fromJson(timestamp, json);
      case PlayerJournalSupercruiseEntryEventRecord.type:
        return PlayerJournalSupercruiseEntryEventRecord.fromJson(
          timestamp,
          json,
        );
      case PlayerJournalSupercruiseExitEventRecord.type:
        return PlayerJournalSupercruiseExitEventRecord.fromJson(
          timestamp,
          json,
        );
      case PlayerJournalApproachBodyEventRecord.type:
        return PlayerJournalApproachBodyEventRecord.fromJson(timestamp, json);
      case PlayerJournalTouchdownEventRecord.type:
        return PlayerJournalTouchdownEventRecord.fromJson(timestamp, json);
      case PlayerJournalLiftoffEventRecord.type:
        return PlayerJournalLiftoffEventRecord.fromJson(timestamp, json);
      case PlayerJournalDiedEventRecord.type:
        return PlayerJournalDiedEventRecord.fromJson(timestamp, json);
      case PlayerJournalResurrectEventRecord.type:
        return PlayerJournalResurrectEventRecord.fromJson(timestamp, json);
      case PlayerJournalInterdictedEventRecord.type:
        return PlayerJournalInterdictedEventRecord.fromJson(timestamp, json);
      case PlayerJournalHullDamageEventRecord.type:
        return PlayerJournalHullDamageEventRecord.fromJson(timestamp, json);
      case PlayerJournalShieldStateEventRecord.type:
        return PlayerJournalShieldStateEventRecord.fromJson(timestamp, json);
      case PlayerJournalFuelScoopEventRecord.type:
        return PlayerJournalFuelScoopEventRecord.fromJson(timestamp, json);
      case PlayerJournalRefuelAllEventRecord.type:
        return PlayerJournalRefuelAllEventRecord.fromJson(timestamp, json);
      case PlayerJournalRepairEventRecord.type:
        return PlayerJournalRepairEventRecord.fromJson(timestamp, json);

      default:
        return _createGenericOrUnknown(timestamp, event);
    }
  }

  /// A [PlayerJournalGenericEventRecord] for an event of the catalogue, a
  /// [PlayerJournalUnknownEventRecord] - logged once per name - for any other.
  static PlayerJournalEventRecord _createGenericOrUnknown(
    final DateTime timestamp,
    final String event,
  ) {
    final definition = journalEventDefinition(event);
    if (definition != null) {
      return PlayerJournalGenericEventRecord(
        timestamp: timestamp,
        definition: definition,
      );
    }
    _reportOnce(
      'Unknown journal event "$event": not in the catalogue, its records '
      'are dropped.',
      event,
    );
    return PlayerJournalUnknownEventRecord(timestamp: timestamp, event: event);
  }

  static final Set<String> _reported = {};

  /// Where unknown events and events that could not be parsed are reported,
  /// each name once per run: a journal may hold thousands of them. A warning
  /// of the log.
  @visibleForTesting
  static void Function(String message) reportProblem = (final message) =>
      logger.w(message);

  /// Forgets which names were reported, so that tests can observe reports.
  @visibleForTesting
  static void resetReports() => _reported.clear();

  static void _reportOnce(final String message, final String key) =>
      warnOnce(key, message);

  /// Reports [message] as a warning - the first time for [key] only, so that
  /// a problem of every line of a journal does not flood the log.
  ///
  /// With a journal of a game version E.D.N.A. does not know (see
  /// [currentJournalFormat]) such problems are expected; the warning says so.
  static void warnOnce(final String key, final String message) {
    if (_reported.add(key)) {
      reportProblem(switch (currentJournalFormat) {
        JournalFormat.outdated =>
          '$message (expected: the journal is of game version '
              '$currentJournalGameVersion, older than E.D.N.A. supports)',
        JournalFormat.newer =>
          '$message (expected: the journal is of game version '
              '$currentJournalGameVersion, newer than E.D.N.A. knows)',
        _ => message,
      });
    }
  }

  /// Sets [currentJournalFormat] from the `gameversion` of a `Fileheader`.
  /// A version E.D.N.A. does not know is told once in the log; the journal is
  /// read on regardless, and problems of its lines are then expected.
  static void judgeFormat(final String gameVersion) {
    final format = journalFormatOf(gameVersion);
    currentJournalFormat = format;
    currentJournalGameVersion = gameVersion;
    if (format.expectsProblems && _reported.add('format:$gameVersion')) {
      reportProblem(
        'Journal of game version $gameVersion: '
        '${format == JournalFormat.newer ? 'newer than E.D.N.A. knows' : 'older than E.D.N.A. supports'}'
        '. It is read anyway; lines which cannot be read are expected.',
      );
    }
  }

  factory PlayerJournalEventRecord.fromJson(final Map<String, dynamic> json) {
    try {
      final record = _createFromJson(json);
      record._rawJson = json;
      return record;
    } catch (e) {
      // A dedicated record could not be built, e.g. because a field it
      // requires is missing or of another type. The event is still kept, with
      // its catalogue entry if it has one, so that one odd line loses nothing.
      final timestamp = json['timestamp'] != null
          ? (DateTime.tryParse(json['timestamp'].toString()) ??
                DateTime.now().toUtc())
          : DateTime.now().toUtc();
      final event = json['event'] != null
          ? json['event'].toString()
          : 'Unknown';
      if (journalEventDefinition(event) != null) {
        _reportOnce('Could not parse journal event "$event": $e', '!$event');
      }
      final record = _createGenericOrUnknown(timestamp, event);
      record._rawJson = json;
      return record;
    }
  }

  /// Parses one journal line; throws a [FormatException] if it is not a JSON
  /// object, see [tryParse].
  factory PlayerJournalEventRecord.fromString(final String jsonString) {
    final json = jsonDecode(jsonString);
    if (json is! Map<String, dynamic>) {
      throw FormatException('A journal line must be a JSON object', jsonString);
    }
    return PlayerJournalEventRecord.fromJson(json);
  }

  /// Parses one journal line, `null` if it is not a JSON object - e.g. cut
  /// short because the game crashed while writing it. Never throws, so that a
  /// bad line cannot end the reading of a journal.
  static PlayerJournalEventRecord? tryParse(final String line) {
    if (line.trim().isEmpty) return null;
    try {
      return PlayerJournalEventRecord.fromString(line);
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() {
    return '[$timestamp] $event';
  }
}

/// The name of a faction field: a plain string in old journals, an object
/// (`{"Name": ..., "FactionState": ...}`) in current ones.
String? _factionName(final Object? value) => switch (value) {
  final String name => name,
  {'Name': final String name} => name,
  _ => null,
};

/// Materials by name and how many: a list of `{"Name": ..., "Count": ...}`
/// in current journals, a map of name to count in old ones (before 3.0).
Map<String, int>? _counts(final Object? value) => switch (value) {
  final List<dynamic> items => {
    for (final item in items)
      if (item case {'Name': final String name, 'Count': final num count})
        name: count.toInt(),
  },
  final Map<String, dynamic> counts => {
    for (final MapEntry(:key, :value) in counts.entries)
      if (value is num) key: value.toInt(),
  },
  _ => null,
};

/// The state of a faction field written as an object, see [_factionName].
String? _factionState(final Object? value) => switch (value) {
  {'FactionState': final String state} => state,
  _ => null,
};
