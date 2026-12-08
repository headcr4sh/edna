import 'package:edna/player_journal/player_journal.dart';

/// The ship landed on a planet.
class PlayerJournalTouchdownEventRecord extends PlayerJournalEventRecord {
  static const type = 'Touchdown';

  final bool? _playerControlled;
  bool? get playerControlled => _playerControlled;

  final double? _latitude;
  double? get latitude => _latitude;

  final double? _longitude;
  double? get longitude => _longitude;

  final String? _nearestDestination;
  String? get nearestDestination => _nearestDestination;

  final String? _nearestDestinationLocalised;

  /// [nearestDestination] as the player sees it, falling back to the raw value.
  String? get nearestDestinationLocalised =>
      _nearestDestinationLocalised ?? _nearestDestination;

  final String? _starSystem;
  String? get starSystem => _starSystem;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final String? _body;
  String? get body => _body;

  final int? _bodyId;
  int? get bodyId => _bodyId;

  final bool? _onStation;
  bool? get onStation => _onStation;

  final bool? _onPlanet;
  bool? get onPlanet => _onPlanet;

  final bool? _taxi;
  bool? get taxi => _taxi;

  final bool? _multicrew;
  bool? get multicrew => _multicrew;

  PlayerJournalTouchdownEventRecord({
    required super.timestamp,
    final bool? playerControlled,
    final double? latitude,
    final double? longitude,
    final String? nearestDestination,
    final String? nearestDestinationLocalised,
    final String? starSystem,
    final int? systemAddress,
    final String? body,
    final int? bodyId,
    final bool? onStation,
    final bool? onPlanet,
    final bool? taxi,
    final bool? multicrew,
  }) : _playerControlled = playerControlled,
       _latitude = latitude,
       _longitude = longitude,
       _nearestDestination = nearestDestination,
       _nearestDestinationLocalised = nearestDestinationLocalised,
       _starSystem = starSystem,
       _systemAddress = systemAddress,
       _body = body,
       _bodyId = bodyId,
       _onStation = onStation,
       _onPlanet = onPlanet,
       _taxi = taxi,
       _multicrew = multicrew,
       super(event: PlayerJournalTouchdownEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalTouchdownEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalTouchdownEventRecord(
      timestamp: timestamp,
      playerControlled: f.boolean('PlayerControlled'),
      latitude: f.decimal('Latitude'),
      longitude: f.decimal('Longitude'),
      nearestDestination: f.string('NearestDestination'),
      nearestDestinationLocalised: f.string('NearestDestination_Localised'),
      starSystem: f.string('StarSystem'),
      systemAddress: f.integer('SystemAddress'),
      body: f.string('Body'),
      bodyId: f.integer('BodyID'),
      onStation: f.boolean('OnStation'),
      onPlanet: f.boolean('OnPlanet'),
      taxi: f.boolean('Taxi'),
      multicrew: f.boolean('Multicrew'),
    );
  }
}
