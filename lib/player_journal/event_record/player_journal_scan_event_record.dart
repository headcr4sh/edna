import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalScanEventRecord extends PlayerJournalEventRecord {
  static const type = 'Scan';

  final String? _bodyname;
  String? get bodyname => _bodyname;

  final double? _distancefromarrivalls;
  double? get distancefromarrivalls => _distancefromarrivalls;

  final bool? _tidallock;
  bool? get tidallock => _tidallock;

  final String? _terraformstate;
  String? get terraformstate => _terraformstate;

  final String? _planetclass;
  String? get planetclass => _planetclass;

  final String? _atmosphere;
  String? get atmosphere => _atmosphere;

  final String? _atmospheretype;
  String? get atmospheretype => _atmospheretype;

  final String? _volcanism;
  String? get volcanism => _volcanism;

  final double? _massem;
  double? get massem => _massem;

  final double? _radius;
  double? get radius => _radius;

  final double? _surfacegravity;
  double? get surfacegravity => _surfacegravity;

  final double? _surfacetemperature;
  double? get surfacetemperature => _surfacetemperature;

  final double? _surfacepressure;
  double? get surfacepressure => _surfacepressure;

  final bool? _landable;
  bool? get landable => _landable;

  final Map<String, dynamic>? _materials;
  Map<String, dynamic>? get materials => _materials;

  final double? _semimajoraxis;
  double? get semimajoraxis => _semimajoraxis;

  final double? _eccentricity;
  double? get eccentricity => _eccentricity;

  final double? _orbitalinclination;
  double? get orbitalinclination => _orbitalinclination;

  final double? _periapsis;
  double? get periapsis => _periapsis;

  final double? _orbitalperiod;
  double? get orbitalperiod => _orbitalperiod;

  final double? _rotationperiod;
  double? get rotationperiod => _rotationperiod;

  PlayerJournalScanEventRecord({
    required super.timestamp,
    this._bodyname,
    this._distancefromarrivalls,
    this._tidallock,
    this._terraformstate,
    this._planetclass,
    this._atmosphere,
    this._atmospheretype,
    this._volcanism,
    this._massem,
    this._radius,
    this._surfacegravity,
    this._surfacetemperature,
    this._surfacepressure,
    this._landable,
    this._materials,
    this._semimajoraxis,
    this._eccentricity,
    this._orbitalinclination,
    this._periapsis,
    this._orbitalperiod,
    this._rotationperiod,
  }) : super(event: PlayerJournalScanEventRecord.type);
}
