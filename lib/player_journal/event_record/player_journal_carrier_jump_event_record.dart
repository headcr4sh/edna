import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalCarrierJumpEventRecord extends PlayerJournalEventRecord {
  static const type = 'CarrierJump';

  final bool? _docked;
  bool? get docked => _docked;

  final String? _stationname;
  String? get stationname => _stationname;

  final String? _stationtype;
  String? get stationtype => _stationtype;

  final int? _marketid;
  int? get marketid => _marketid;

  final Map<String, dynamic>? _stationfaction;
  Map<String, dynamic>? get stationfaction => _stationfaction;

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

  final bool? _taxi;
  bool? get taxi => _taxi;

  final bool? _multicrew;
  bool? get multicrew => _multicrew;

  final String? _starsystem;
  String? get starsystem => _starsystem;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final List<dynamic>? _starpos;
  List<dynamic>? get starpos => _starpos;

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

  final String? _body;
  String? get body => _body;

  final int? _bodyId;
  int? get bodyId => _bodyId;

  final String? _bodytype;
  String? get bodytype => _bodytype;

  final String? _controllingpower;
  String? get controllingpower => _controllingpower;

  final List<dynamic>? _powers;
  List<dynamic>? get powers => _powers;

  final String? _powerplaystate;
  String? get powerplaystate => _powerplaystate;

  final double? _powerplaystatecontrolprogress;
  double? get powerplaystatecontrolprogress => _powerplaystatecontrolprogress;

  final int? _powerplaystatereinforcement;
  int? get powerplaystatereinforcement => _powerplaystatereinforcement;

  final int? _powerplaystateundermining;
  int? get powerplaystateundermining => _powerplaystateundermining;

  final List<dynamic>? _factions;
  List<dynamic>? get factions => _factions;

  final Map<String, dynamic>? _systemfaction;
  Map<String, dynamic>? get systemfaction => _systemfaction;

  PlayerJournalCarrierJumpEventRecord({
    required super.timestamp,
    this._docked,
    this._stationname,
    this._stationtype,
    this._marketid,
    this._stationfaction,
    this._stationgovernment,
    this._stationgovernmentLocalised,
    this._stationservices,
    this._stationeconomy,
    this._stationeconomyLocalised,
    this._stationeconomies,
    this._taxi,
    this._multicrew,
    this._starsystem,
    this._systemAddress,
    this._starpos,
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
    this._body,
    this._bodyId,
    this._bodytype,
    this._controllingpower,
    this._powers,
    this._powerplaystate,
    this._powerplaystatecontrolprogress,
    this._powerplaystatereinforcement,
    this._powerplaystateundermining,
    this._factions,
    this._systemfaction,
  }) : super(event: PlayerJournalCarrierJumpEventRecord.type);
}
