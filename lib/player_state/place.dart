import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem, JumpLog;
import 'package:edna/player_state/state_table.dart' show StateTable;

/// Where the commander is, or was when they left the game.
final class Place {
  const Place({
    required this.system,
    this.address,
    this.position,
    this.body,
    this.bodyId,
    this.bodyType,
    this.docked = false,
    this.station,
    this.stationType,
    this.marketId,
  });

  final String system;
  final int? address;

  /// The system with its coordinates, `null` if the journal did not tell them.
  final GalaxySystem? position;

  /// The body the commander arrived at, or is near to.
  final String? body;
  final int? bodyId;
  final String? bodyType;

  /// Whether the ship is docked at [station]. On foot the station is told
  /// without it.
  final bool docked;
  final String? station;
  final String? stationType;
  final int? marketId;

  Map<String, Object?> toJson() => {
    'system': system,
    'address': ?address,
    'x': ?position?.x,
    'y': ?position?.y,
    'z': ?position?.z,
    'starClass': ?position?.starClass,
    'body': ?body,
    'bodyId': ?bodyId,
    'bodyType': ?bodyType,
    'docked': docked,
    'station': ?station,
    'stationType': ?stationType,
    'marketId': ?marketId,
  };

  static Place? tryFromJson(final Object? json) {
    if (json is! Map || json['system'] is! String) return null;
    String? text(final String key) =>
        json[key] is String ? json[key] as String : null;
    int? whole(final String key) => json[key] is int ? json[key] as int : null;
    return Place(
      system: json['system'] as String,
      address: whole('address'),
      position: GalaxySystem.tryFromJson({...json, 'name': json['system']}),
      body: text('body'),
      bodyId: whole('bodyId'),
      bodyType: text('bodyType'),
      docked: json['docked'] == true,
      station: text('station'),
      stationType: text('stationType'),
      marketId: whole('marketId'),
    );
  }
}

/// Follows the commander: jumps, stations, bodies.
class PlaceTracker {
  static const tables = [
    StateTable('commander_place', {
      'system': 'system TEXT',
      'address': 'system_address INTEGER',
      'x': 'x REAL',
      'y': 'y REAL',
      'z': 'z REAL',
      'starClass': 'star_class TEXT',
      'body': 'body TEXT',
      'bodyId': 'body_id INTEGER',
      'bodyType': 'body_type TEXT',
      'docked': 'docked BOOLEAN',
      'station': 'station TEXT',
      'stationType': 'station_type TEXT',
      'marketId': 'market_id INTEGER',
    }),
  ];

  static const events = {
    'Location',
    'FSDJump',
    'CarrierJump',
    'Docked',
    'Undocked',
    'SupercruiseEntry',
    'SupercruiseExit',
    'ApproachBody',
    'LeaveBody',
    'Touchdown',
    'Liftoff',
    'Embark',
    'Disembark',
  };

  Place? _place;
  Place? get place => _place;

  void clear() => _place = null;
  Object? toJson() => _place?.toJson();
  void restore(final Object? json) => _place = Place.tryFromJson(json);

  /// Takes the journal event [json] into account; returns whether it told
  /// where the commander is.
  bool apply(final Map<String, dynamic> json) {
    final event = json['event'];
    if (!events.contains(event)) return false;
    final before = _place;
    final system = _text(json['StarSystem']) ?? before?.system;
    if (system == null) return false;
    final arrival =
        event == 'Location' || event == 'FSDJump' || event == 'CarrierJump';
    final address = json['SystemAddress'] is int
        ? json['SystemAddress'] as int
        : null;
    final same =
        before != null &&
        (address == null || before.address == null
            ? before.system == system
            : before.address == address);
    final known = same ? before : null;
    // `Liftoff` and `Undocked` of a ship which leaves without its pilot.
    if (json['PlayerControlled'] == false) return false;

    // Where the event tells of a station, it is the one the commander is at.
    final stays =
        event != 'Undocked' &&
        event != 'SupercruiseEntry' &&
        event != 'SupercruiseExit' &&
        !arrival;
    final station = event == 'Undocked' ? null : _station(json);
    final body = event == 'LeaveBody' ? null : _text(json['Body']);
    final near =
        body == null &&
        !arrival &&
        event != 'LeaveBody' &&
        event != 'SupercruiseEntry';
    // An event which names the same body may leave out what it is.
    final sameBody = near || (body != null && body == known?.body);
    final bodyId = json['BodyID'];
    _place = Place(
      system: system,
      address: address ?? known?.address,
      position: JumpLog.systemOf(json) ?? known?.position,
      body: near ? known?.body : body,
      bodyId: body != null && bodyId is int
          ? bodyId
          : sameBody
          ? known?.bodyId
          : null,
      bodyType: body != null && json['BodyType'] is String
          ? json['BodyType'] as String
          : sameBody
          ? known?.bodyType
          : null,
      docked: switch (event) {
        'Docked' => true,
        'Location' || 'CarrierJump' => json['Docked'] == true,
        _ => stays && known?.docked == true,
      },
      station: station ?? (stays ? known?.station : null),
      stationType: station != null
          ? _text(json['StationType'])
          : stays
          ? known?.stationType
          : null,
      marketId: station != null
          ? (json['MarketID'] is int ? json['MarketID'] as int : null)
          : stays
          ? known?.marketId
          : null,
    );
    return _place!.toJson().toString() != before?.toJson().toString();
  }

  static String? _station(final Map<String, dynamic> json) =>
      _text(json['StationName_Localised']) ?? _text(json['StationName']);

  static String? _text(final Object? value) =>
      value is String && value.isNotEmpty ? value : null;
}
