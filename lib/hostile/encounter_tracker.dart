import 'package:edna/chat/chat_model.dart' show cleanCommanderName;
import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/hostile/commander_db.dart' show CommanderRecord;
import 'package:edna/hostile/hostile_model.dart';

/// What the journal tells about other commanders: who the player met, where,
/// what they did, and who is a friend. The one place which makes this of an
/// event, old or new: the journal import keeps it in `galaxy.db`, the
/// session shows who is around with it, see `HostileTracker`.
///
/// Commanders of the player's wing are never counted as hostile.
abstract class EncounterTracker {
  static const events = {
    'Commander',
    'LoadGame',
    'Shutdown',
    'Friends',
    'Location',
    'FSDJump',
    'CarrierJump',
    'WingJoin',
    'WingAdd',
    'WingLeave',
    'Died',
    'Interdicted',
    'CrimeVictim',
    'PVPKill',
    'CommitCrime',
    ...chatty,
  };

  /// Those which mostly tell of NPCs: of a commander only if [named] matches.
  static const chatty = {'ShipTargeted', 'ReceiveText'};

  /// How the game names commanders, rather than NPCs: it decorates their
  /// names, or writes `Cmdr` before them.
  static final named = RegExp(r'"(?:\$cmdr_decorate|[Cc][Mm][Dd][Rr]\s)');

  String? _own;
  String? _system;
  final Set<String> _wing = {};

  /// Where the player is, `null` if the game did not tell.
  String? get system => _system;

  /// Whether the player met the commander of the [key] before.
  bool isKnown(final String key);

  /// [name] was noticed at [at], in the current [system].
  void onSeen(
    final String name,
    final DateTime at, {
    final String? ship,
    final String? rank,
  });

  void onEncounter(final Encounter encounter);

  void onFriend(final Friend friend);

  /// Removed in the game, or a request declined.
  void onFriendLost(final String name, final DateTime at);

  /// What later events are understood with.
  Map<String, Object?> contextToJson() => {
    'own': ?_own,
    'system': ?_system,
    'wing': [..._wing],
  };

  void restoreContext(final Object? json) {
    final saved = json! as Map;
    _own = saved['own'] as String?;
    _system = saved['system'] as String?;
    _wing
      ..clear()
      ..addAll((saved['wing'] as List).cast());
  }

  void clearContext() {
    _own = _system = null;
    _wing.clear();
  }

  static bool _isCommander(final String raw) =>
      raw.startsWith(r'$cmdr_decorate') ||
      RegExp(r'^cmdr\s', caseSensitive: false).hasMatch(raw);

  static String? _string(final Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  /// Takes [json], a journal event.
  void apply(final Map<String, dynamic> json) {
    final at =
        DateTime.tryParse('${json['timestamp']}')?.toUtc() ??
        DateTime.now().toUtc();
    switch (json['event']) {
      case 'Commander':
        _own = commanderKey(_string(json['Name']) ?? '');
      case 'LoadGame':
        _own = commanderKey(_string(json['Commander']) ?? '');
        _system = null;
      case 'Shutdown':
        _system = null;
      case 'Friends':
        final name = _string(json['Name']);
        if (name == null) return;
        final status = switch (json['Status']) {
          'Online' => FriendStatus.online,
          'Offline' => FriendStatus.offline,
          'Requested' => FriendStatus.requested,
          'Added' => FriendStatus.unknown,
          _ => null,
        };
        // Declined or Lost: no friend (any more).
        if (status == null) return onFriendLost(name, at);
        onFriend(Friend(name: name, status: status, at: at));
      case 'Location' || 'FSDJump' || 'CarrierJump':
        _system = _string(json['StarSystem']) ?? _system;
      case 'WingJoin':
        _wing
          ..clear()
          ..addAll([
            for (final o
                in json['Others'] is List ? json['Others'] as List : [])
              if (_string(o is Map ? o['Name'] : o) case final n?)
                commanderKey(cleanCommanderName(n)),
          ]);
      case 'WingAdd':
        if (_string(json['Name']) case final n?) {
          _wing.add(commanderKey(cleanCommanderName(n)));
        }
      case 'WingLeave':
        _wing.clear();
      case 'Died':
        final killers = [
          if (_string(json['KillerName']) case final n?)
            (n, _string(json['KillerShip']), _string(json['KillerRank'])),
          if (json['Killers'] is List)
            for (final k in json['Killers'] as List)
              if (k is Map && _string(k['Name']) != null)
                (_string(k['Name'])!, _string(k['Ship']), _string(k['Rank'])),
        ];
        for (final (raw, ship, rank) in killers) {
          if (!_isCommander(raw)) continue;
          final name = cleanCommanderName(raw);
          _see(name, at, ship: ship, rank: rank);
          _add(name, at, EncounterKind.killedYou, detail: ship);
        }
      case 'Interdicted':
        final raw = _string(json['Interdictor']);
        if (json['IsPlayer'] != true || raw == null) return;
        final name = cleanCommanderName(raw);
        _see(name, at, rank: _string(json['CombatRank']));
        _add(name, at, EncounterKind.interdictedYou);
      case 'CrimeVictim':
        final raw = _string(json['Offender']);
        if (raw == null || raw.startsWith(r'$') && !_isCommander(raw)) return;
        final name = cleanCommanderName(raw);
        _see(name, at);
        _add(
          name,
          at,
          EncounterKind.crimeAgainstYou,
          detail: _string(json['CrimeType']),
        );
      case 'PVPKill':
        if (_string(json['Victim']) case final raw?) {
          _add(cleanCommanderName(raw), at, EncounterKind.youProvoked);
        }
      case 'CommitCrime':
        // NPCs are victims far more often than commanders: only those met
        // before count, e.g. by targeting them.
        final raw = _string(json['Victim']);
        if (raw == null) return;
        final name = cleanCommanderName(raw);
        if (!isKnown(commanderKey(name))) return;
        _add(
          name,
          at,
          EncounterKind.youProvoked,
          detail: _string(json['CrimeType']),
        );
      case 'ShipTargeted':
        final raw = _string(json['PilotName']);
        if (json['TargetLocked'] != true || raw == null || !_isCommander(raw)) {
          return;
        }
        _see(
          cleanCommanderName(raw),
          at,
          ship: _string(json['Ship_Localised']) ?? _string(json['Ship']),
          rank: _string(json['PilotRank']),
        );
      case 'ReceiveText':
        final raw = _string(json['From']);
        if (json['Channel'] != 'local' || raw == null || !_isCommander(raw)) {
          return;
        }
        _see(cleanCommanderName(raw), at);
    }
  }

  void _see(
    final String name,
    final DateTime at, {
    final String? ship,
    final String? rank,
  }) {
    final key = commanderKey(name);
    if (key.isEmpty || key == _own) return;
    onSeen(name, at, ship: ship, rank: rank);
  }

  void _add(
    final String name,
    final DateTime at,
    final EncounterKind kind, {
    final String? detail,
  }) {
    final key = commanderKey(name);
    if (key.isEmpty || key == _own || _wing.contains(key)) return;
    onEncounter(
      Encounter(
        name: name,
        at: at,
        kind: kind,
        system: _system,
        detail: detail,
      ),
    );
  }
}

/// Collects what a journal file tells of other commanders, for `galaxy.db`:
/// see `CommanderDb.write`.
final class JournalEncounters extends EncounterTracker {
  /// [known] are the keys of the commanders met before.
  JournalEncounters(this.known);

  final Set<String> known;

  final Map<String, CommanderRecord> met = {};
  final List<Encounter> encounters = [];

  /// The last word on each friend: no [Friend] if they are none any more.
  final Map<String, (DateTime, Friend?)> friends = {};

  bool get isEmpty => met.isEmpty && encounters.isEmpty && friends.isEmpty;

  @override
  bool isKnown(final String key) => met.containsKey(key) || known.contains(key);

  @override
  void onSeen(
    final String name,
    final DateTime at, {
    final String? ship,
    final String? rank,
  }) {
    final key = commanderKey(name);
    met[key] = (met[key] ?? CommanderRecord(name: name, lastSeen: at)).seen(
      at: at,
      system: system,
      ship: ship,
      rank: rank,
    );
  }

  @override
  void onEncounter(final Encounter encounter) => encounters.add(encounter);

  @override
  void onFriend(final Friend friend) =>
      friends[commanderKey(friend.name)] = (friend.at, friend);

  @override
  void onFriendLost(final String name, final DateTime at) =>
      friends[commanderKey(name)] = (at, null);
}
