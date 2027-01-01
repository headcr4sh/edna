import 'package:edna/missions/mission_model.dart';
import 'package:edna/player_state/state_table.dart';

/// What the journal says about the missions of the player: `MissionAccepted`
/// adds one, `MissionRedirected`, `CargoDepot` and `Passengers` update it,
/// `MissionCompleted` and `MissionAbandoned` remove it, `MissionFailed` marks
/// it failed. The `Missions` event at every login tells which missions are
/// still there: the others are gone, missions taken before E.D.N.A. watched
/// are added as far as the event tells.
///
/// It keeps track of where the player is, too: that is where a mission was
/// taken.
class MissionTracker {
  static const tables = [
    StateTable(
      'commander_mission',
      {
        'id': 'mission_id INTEGER',
        'name': 'name TEXT',
        'title': 'title TEXT',
        'state': 'state TEXT',
        'faction': 'faction TEXT',
        'originSystem': 'origin_system TEXT',
        'originStation': 'origin_station TEXT',
        'destinationSystem': 'destination_system TEXT',
        'destinationStation': 'destination_station TEXT',
        'destinationSettlement': 'destination_settlement TEXT',
        'expiry': 'expiry TEXT',
        'reward': 'reward INTEGER',
        'commodity': 'commodity TEXT',
        'count': 'count INTEGER',
        'delivered': 'delivered INTEGER',
        'passengers': 'passengers INTEGER',
        'passengerType': 'passenger_type TEXT',
        'vip': 'vip BOOLEAN',
        'wanted': 'wanted BOOLEAN',
        'target': 'target TEXT',
        'killCount': 'kill_count INTEGER',
        'wing': 'wing BOOLEAN',
        'redirected': 'redirected BOOLEAN',
        'accepted': 'accepted TEXT',
      },
      at: 'missions',
      index: 'position',
    ),
    StateTable('commander_mission_giver', {
      'system': 'system TEXT',
      'station': 'station TEXT',
    }),
  ];

  static const events = {
    'Location',
    'FSDJump',
    'CarrierJump',
    'Docked',
    'Undocked',
    'MissionAccepted',
    'MissionRedirected',
    'CargoDepot',
    'Passengers',
    'MissionCompleted',
    'MissionAbandoned',
    'MissionFailed',
    'Missions',
  };

  /// The missions and where the player is, to go on from with [restore].
  Map<String, Object?> toJson() => {
    'missions': [for (final m in missions) m.toJson()],
    'system': ?_system,
    'station': ?_station,
  };

  void restore(final Object? json) {
    clear();
    if (json is! Map) return;
    for (final m in Mission.listFromJson(json['missions'])) {
      _missions[m.id] = m;
    }
    _system = _string(json['system']);
    _station = _string(json['station']);
  }

  final Map<int, Mission> _missions = {};
  String? _system;
  String? _station;

  /// The missions, those running out first first; missions without expiry
  /// last.
  List<Mission> get missions {
    final list = _missions.values.toList()
      ..sort((a, b) {
        final ea = a.expiry, eb = b.expiry;
        if (ea == null && eb == null) return a.id.compareTo(b.id);
        if (ea == null) return 1;
        if (eb == null) return -1;
        return ea.compareTo(eb);
      });
    return list;
  }

  /// Takes the journal event [json] into account, returns whether the
  /// missions changed.
  bool apply(final Map<String, dynamic> json) {
    final at = _time(json['timestamp']);
    switch (json['event']) {
      case 'Location':
        _system = _string(json['StarSystem']) ?? _system;
        _station = json['Docked'] == true ? _stationIn(json) : null;
        return false;
      case 'FSDJump' || 'CarrierJump':
        _system = _string(json['StarSystem']) ?? _system;
        _station = json['Docked'] == true ? _stationIn(json) : null;
        return false;
      case 'Docked':
        _system = _string(json['StarSystem']) ?? _system;
        _station = _stationIn(json);
        return false;
      case 'Undocked':
        _station = null;
        return false;
      case 'MissionAccepted':
        final id = _int(json['MissionID']);
        final name = _string(json['Name']);
        if (id == null || name == null) return false;
        _missions[id] = Mission(
          id: id,
          name: name,
          title: _string(json['LocalisedName']) ?? missionTitleFromName(name),
          faction: _string(json['Faction']),
          originSystem: _system,
          originStation: _station,
          destinationSystem: _string(json['DestinationSystem']),
          destinationStation: _string(json['DestinationStation']),
          destinationSettlement: _string(json['DestinationSettlement']),
          expiry: _time(json['Expiry']),
          reward: _int(json['Reward']),
          commodity:
              _string(json['Commodity_Localised']) ??
              _string(json['Commodity']),
          count: _int(json['Count']) ?? _int(json['KillCount']),
          passengers: _int(json['PassengerCount']),
          passengerType: _string(json['PassengerType']),
          vip: json['PassengerVIPs'] == true,
          wanted: json['PassengerWanted'] == true,
          target: _string(json['Target_Localised']) ?? _string(json['Target']),
          killCount: _int(json['KillCount']),
          wing: json['Wing'] == true,
          accepted: at,
        );
        return true;
      case 'MissionRedirected':
        final mission = _missions[_int(json['MissionID'])];
        if (mission == null) return false;
        _missions[mission.id] = mission.copyWith(
          destinationSystem: _string(json['NewDestinationSystem']),
          destinationStation: _string(json['NewDestinationStation']),
          redirected: true,
        );
        return true;
      case 'MissionCompleted' || 'MissionAbandoned':
        return _missions.remove(_int(json['MissionID'])) != null;
      case 'MissionFailed':
        final mission = _missions[_int(json['MissionID'])];
        if (mission == null) return false;
        _missions[mission.id] = mission.copyWith(state: MissionState.failed);
        return true;
      case 'CargoDepot':
        final mission = _missions[_int(json['MissionID'])];
        if (mission == null) return false;
        _missions[mission.id] = mission.copyWith(
          count: _int(json['TotalItemsToDeliver']),
          delivered: _int(json['ItemsDelivered']),
        );
        return true;
      case 'Passengers':
        final manifest = json['Manifest'];
        if (manifest is! List) return false;
        var changed = false;
        for (final p in manifest) {
          if (p is! Map) continue;
          final mission = _missions[_int(p['MissionID'])];
          if (mission == null) continue;
          _missions[mission.id] = mission.copyWith(
            passengers: _int(p['Count']),
            passengerType: _string(p['Type']),
            vip: p['VIP'] == true,
            wanted: p['Wanted'] == true,
          );
          changed = true;
        }
        return changed;
      case 'Missions':
        return _login(json, at);
    }
    return false;
  }

  /// The `Missions` event: what the game knows at login.
  bool _login(final Map<String, dynamic> json, final DateTime? at) {
    final listed = <int, MissionState>{};
    final fresh = <Mission>[];
    for (final (key, state) in const [
      ('Active', MissionState.active),
      ('Complete', MissionState.complete),
      ('Failed', MissionState.failed),
    ]) {
      final list = json[key];
      if (list is! List) continue;
      for (final m in list) {
        if (m is! Map) continue;
        final id = _int(m['MissionID']);
        if (id == null) continue;
        listed[id] = state;
        final expires = _int(m['Expires']);
        final expiry = at != null && expires != null && expires > 0
            ? at.add(Duration(seconds: expires))
            : null;
        final known = _missions[id];
        if (known != null) {
          _missions[id] = known.copyWith(state: state, expiry: expiry);
        } else {
          final name = _string(m['Name']) ?? 'Mission';
          fresh.add(
            Mission(
              id: id,
              name: name,
              title: missionTitleFromName(name),
              state: state,
              expiry: expiry,
            ),
          );
        }
      }
    }
    _missions.removeWhere((id, _) => !listed.containsKey(id));
    for (final m in fresh) {
      _missions[m.id] = m;
    }
    return true;
  }

  void clear() {
    _missions.clear();
    _system = null;
    _station = null;
  }

  static String? _stationIn(final Map<String, dynamic> json) =>
      _string(json['StationName_Localised']) ?? _string(json['StationName']);

  static String? _string(final Object? v) =>
      v is String && v.isNotEmpty ? v : null;

  static int? _int(final Object? v) => v is num ? v.toInt() : null;

  static DateTime? _time(final Object? v) =>
      v is String ? DateTime.tryParse(v)?.toUtc() : null;
}
