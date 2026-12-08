import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalLocationEventRecord extends PlayerJournalEventRecord {
  static const type = 'Location';

  final bool? _docked;
  bool? get docked => _docked;

  final String? _stationname;
  String? get stationname => _stationname;

  final String? _stationtype;
  String? get stationtype => _stationtype;

  final String? _starsystem;
  String? get starsystem => _starsystem;

  final List<dynamic>? _starpos;
  List<dynamic>? get starpos => _starpos;

  final String? _allegiance;
  String? get allegiance => _allegiance;

  final String? _economy;
  String? get economy => _economy;

  final String? _economyLocalised;
  String? get economyLocalised => _economyLocalised;

  final String? _government;
  String? get government => _government;

  final String? _governmentLocalised;
  String? get governmentLocalised => _governmentLocalised;

  final String? _security;
  String? get security => _security;

  final String? _securityLocalised;
  String? get securityLocalised => _securityLocalised;

  final String? _body;
  String? get body => _body;

  final String? _bodytype;
  String? get bodytype => _bodytype;

  final String? _faction;
  String? get faction => _faction;

  final String? _factionstate;
  String? get factionstate => _factionstate;

  final int? _marketid;
  int? get marketid => _marketid;

  final String? _stationfaction;
  String? get stationfaction => _stationfaction;

  final String? _stationgovernment;
  String? get stationgovernment => _stationgovernment;

  final String? _stationgovernmentLocalised;
  String? get stationgovernmentLocalised => _stationgovernmentLocalised;

  final List<dynamic>? _stationservices;
  List<dynamic>? get stationservices => _stationservices;

  final String? _stationeconomy;
  String? get stationeconomy => _stationeconomy;

  final String? _stationeconomyLocalised;
  String? get stationeconomyLocalised => _stationeconomyLocalised;

  final List<dynamic>? _stationeconomies;
  List<dynamic>? get stationeconomies => _stationeconomies;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final String? _systemallegiance;
  String? get systemallegiance => _systemallegiance;

  final String? _systemeconomy;
  String? get systemeconomy => _systemeconomy;

  final String? _systemeconomyLocalised;
  String? get systemeconomyLocalised => _systemeconomyLocalised;

  final String? _systemsecondeconomy;
  String? get systemsecondeconomy => _systemsecondeconomy;

  final String? _systemsecondeconomyLocalised;
  String? get systemsecondeconomyLocalised => _systemsecondeconomyLocalised;

  final String? _systemgovernment;
  String? get systemgovernment => _systemgovernment;

  final String? _systemgovernmentLocalised;
  String? get systemgovernmentLocalised => _systemgovernmentLocalised;

  final String? _systemsecurity;
  String? get systemsecurity => _systemsecurity;

  final String? _systemsecurityLocalised;
  String? get systemsecurityLocalised => _systemsecurityLocalised;

  final int? _population;
  int? get population => _population;

  final int? _bodyId;
  int? get bodyId => _bodyId;

  final List<dynamic>? _factions;
  List<dynamic>? get factions => _factions;

  final String? _systemfaction;
  String? get systemfaction => _systemfaction;

  PlayerJournalLocationEventRecord({
    required super.timestamp,
    this._docked,
    this._stationname,
    this._stationtype,
    this._starsystem,
    this._starpos,
    this._allegiance,
    this._economy,
    this._economyLocalised,
    this._government,
    this._governmentLocalised,
    this._security,
    this._securityLocalised,
    this._body,
    this._bodytype,
    this._faction,
    this._factionstate,
    this._marketid,
    this._stationfaction,
    this._stationgovernment,
    this._stationgovernmentLocalised,
    this._stationservices,
    this._stationeconomy,
    this._stationeconomyLocalised,
    this._stationeconomies,
    this._systemAddress,
    this._systemallegiance,
    this._systemeconomy,
    this._systemeconomyLocalised,
    this._systemsecondeconomy,
    this._systemsecondeconomyLocalised,
    this._systemgovernment,
    this._systemgovernmentLocalised,
    this._systemsecurity,
    this._systemsecurityLocalised,
    this._population,
    this._bodyId,
    this._factions,
    this._systemfaction,
  }) : super(event: PlayerJournalLocationEventRecord.type);
}
