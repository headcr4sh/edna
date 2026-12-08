/// Where a mission stands.
enum MissionState {
  /// Under way.
  active,

  /// Done: the reward waits where the mission says (see
  /// [Mission.redirected]).
  complete,

  /// Failed - or expired, as the game tells at the next login.
  failed,
}

/// A mission the player took, as the journal tells about it.
final class Mission {
  const Mission({
    required this.id,
    required this.name,
    required this.title,
    this.state = MissionState.active,
    this.faction,
    this.originSystem,
    this.originStation,
    this.destinationSystem,
    this.destinationStation,
    this.destinationSettlement,
    this.expiry,
    this.reward,
    this.commodity,
    this.count,
    this.delivered,
    this.passengers,
    this.passengerType,
    this.vip = false,
    this.wanted = false,
    this.target,
    this.killCount,
    this.wing = false,
    this.redirected = false,
    this.accepted,
  });

  final int id;

  /// The internal name, e.g. `Mission_Delivery_Boom`.
  final String name;

  /// What the game calls the mission, e.g. `Deliver 12 units of Gold`.
  final String title;

  final MissionState state;
  final String? faction;

  /// Where the mission was taken, if E.D.N.A. saw it.
  final String? originSystem;
  final String? originStation;

  /// Where the mission goes - or, once [redirected], where to hand it in.
  final String? destinationSystem;
  final String? destinationStation;
  final String? destinationSettlement;

  /// When the mission runs out, `null` if not known.
  final DateTime? expiry;

  /// Credits on completion, `null` if not known (or none).
  final int? reward;

  /// The commodity to deliver or collect, in the language of the game.
  final String? commodity;

  /// How many tons of [commodity] (or items) it is about.
  final int? count;

  /// How many of [count] were delivered, as `CargoDepot` tells.
  final int? delivered;

  /// How many passengers travel.
  final int? passengers;
  final String? passengerType;
  final bool vip;
  final bool wanted;

  /// Whom to kill or find, and how many.
  final String? target;
  final int? killCount;

  /// Whether the mission is a wing mission.
  final bool wing;

  /// Whether the game sent the player back to hand it in: the objective is
  /// done.
  final bool redirected;

  final DateTime? accepted;

  /// What is left of the mission at [now], `null` if its expiry is unknown;
  /// negative once it ran out.
  Duration? remaining(final DateTime now) => expiry?.difference(now);

  Mission copyWith({
    final MissionState? state,
    final String? destinationSystem,
    final String? destinationStation,
    final DateTime? expiry,
    final int? delivered,
    final int? count,
    final int? passengers,
    final String? passengerType,
    final bool? vip,
    final bool? wanted,
    final bool? redirected,
  }) => Mission(
    id: id,
    name: name,
    title: title,
    state: state ?? this.state,
    faction: faction,
    originSystem: originSystem,
    originStation: originStation,
    destinationSystem: destinationSystem ?? this.destinationSystem,
    destinationStation: destinationStation ?? this.destinationStation,
    destinationSettlement: destinationSettlement,
    expiry: expiry ?? this.expiry,
    reward: reward,
    commodity: commodity,
    count: count ?? this.count,
    delivered: delivered ?? this.delivered,
    passengers: passengers ?? this.passengers,
    passengerType: passengerType ?? this.passengerType,
    vip: vip ?? this.vip,
    wanted: wanted ?? this.wanted,
    target: target,
    killCount: killCount,
    wing: wing,
    redirected: redirected ?? this.redirected,
    accepted: accepted,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'title': title,
    if (state != MissionState.active) 'state': state.name,
    'faction': ?faction,
    'originSystem': ?originSystem,
    'originStation': ?originStation,
    'destinationSystem': ?destinationSystem,
    'destinationStation': ?destinationStation,
    'destinationSettlement': ?destinationSettlement,
    'expiry': ?expiry?.toUtc().toIso8601String(),
    'reward': ?reward,
    'commodity': ?commodity,
    'count': ?count,
    'delivered': ?delivered,
    'passengers': ?passengers,
    'passengerType': ?passengerType,
    if (vip) 'vip': true,
    if (wanted) 'wanted': true,
    'target': ?target,
    'killCount': ?killCount,
    if (wing) 'wing': true,
    if (redirected) 'redirected': true,
    'accepted': ?accepted?.toUtc().toIso8601String(),
  };

  static Mission? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['id'] is! int ||
        json['name'] is! String ||
        json['title'] is! String) {
      return null;
    }
    String? string(final String key) =>
        json[key] is String ? json[key] as String : null;
    int? integer(final String key) =>
        json[key] is int ? json[key] as int : null;
    DateTime? time(final String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    return Mission(
      id: json['id'] as int,
      name: json['name'] as String,
      title: json['title'] as String,
      state:
          MissionState.values.asNameMap()[json['state']] ?? MissionState.active,
      faction: string('faction'),
      originSystem: string('originSystem'),
      originStation: string('originStation'),
      destinationSystem: string('destinationSystem'),
      destinationStation: string('destinationStation'),
      destinationSettlement: string('destinationSettlement'),
      expiry: time('expiry'),
      reward: integer('reward'),
      commodity: string('commodity'),
      count: integer('count'),
      delivered: integer('delivered'),
      passengers: integer('passengers'),
      passengerType: string('passengerType'),
      vip: json['vip'] == true,
      wanted: json['wanted'] == true,
      target: string('target'),
      killCount: integer('killCount'),
      wing: json['wing'] == true,
      redirected: json['redirected'] == true,
      accepted: time('accepted'),
    );
  }

  static List<Mission> listFromJson(final Object? json) => [
    if (json is List)
      for (final m in json) ?tryFromJson(m),
  ];
}

/// `Mission_Delivery_Boom_name` as `Delivery Boom`: a title for a mission the
/// game named only internally (the `Missions` event at login).
String missionTitleFromName(final String name) {
  var s = name;
  if (s.startsWith('Mission_')) s = s.substring('Mission_'.length);
  if (s.endsWith('_name')) s = s.substring(0, s.length - '_name'.length);
  return s.replaceAll('_', ' ').trim();
}

/// What is left of a mission, for the countdown: `2d 4h`, `3h 12m`, `12m 5s`,
/// or `null` when it ran out.
String? formatRemaining(final Duration remaining) {
  if (remaining.isNegative || remaining == Duration.zero) return null;
  final days = remaining.inDays;
  final hours = remaining.inHours % 24;
  final minutes = remaining.inMinutes % 60;
  final seconds = remaining.inSeconds % 60;
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${minutes}m';
  return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
}
