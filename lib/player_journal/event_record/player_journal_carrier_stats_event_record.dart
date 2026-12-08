import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalCarrierStatsEventRecord extends PlayerJournalEventRecord {
  static const type = 'CarrierStats';

  final int? _carrierid;
  int? get carrierid => _carrierid;

  final String? _callsign;
  String? get callsign => _callsign;

  final String? _name;
  String? get name => _name;

  final String? _dockingaccess;
  String? get dockingaccess => _dockingaccess;

  final bool? _allownotorious;
  bool? get allownotorious => _allownotorious;

  final int? _fuellevel;
  int? get fuellevel => _fuellevel;

  final double? _jumprangecurr;
  double? get jumprangecurr => _jumprangecurr;

  final double? _jumprangemax;
  double? get jumprangemax => _jumprangemax;

  final bool? _pendingdecommission;
  bool? get pendingdecommission => _pendingdecommission;

  final Map<String, dynamic>? _spaceusage;
  Map<String, dynamic>? get spaceusage => _spaceusage;

  final Map<String, dynamic>? _finance;
  Map<String, dynamic>? get finance => _finance;

  final List<dynamic>? _crew;
  List<dynamic>? get crew => _crew;

  final List<dynamic>? _shippacks;
  List<dynamic>? get shippacks => _shippacks;

  final List<dynamic>? _modulepacks;
  List<dynamic>? get modulepacks => _modulepacks;

  PlayerJournalCarrierStatsEventRecord({
    required super.timestamp,
    this._carrierid,
    this._callsign,
    this._name,
    this._dockingaccess,
    this._allownotorious,
    this._fuellevel,
    this._jumprangecurr,
    this._jumprangemax,
    this._pendingdecommission,
    this._spaceusage,
    this._finance,
    this._crew,
    this._shippacks,
    this._modulepacks,
  }) : super(event: PlayerJournalCarrierStatsEventRecord.type);
}
