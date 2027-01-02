import 'package:edna/chat/chat_model.dart' show cleanCommanderName;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;

/// One line of the activity of a wing: somebody joined, an invitation was
/// sent, or a message was written to the wing channel.
final class WingEntry {
  const WingEntry({
    required this.kind,
    required this.at,
    required this.name,
    this.text,
  });

  /// `joined`, `invited`, `message` or `sent` (a message of the player).
  final String kind;
  final DateTime at;

  /// The commander the line is about.
  final String name;
  final String? text;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'at': at.toIso8601String(),
    'name': name,
    if (text != null) 'text': text,
  };

  static WingEntry? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['at']}');
    final kind = json['kind'], name = json['name'];
    if (at == null || kind is! String || name is! String) return null;
    return WingEntry(
      kind: kind,
      at: at,
      name: name,
      text: json['text'] as String?,
    );
  }
}

/// The wing the player is in: who flies with them, whom they invited and what
/// was said in the wing channel.
final class Wing {
  const Wing({
    this.members = const [],
    this.invited = const [],
    this.activity = const [],
    this.since,
    this.membersKnown = true,
    this.ownPlace,
  });

  /// Where the player is in the order of joining the wing, among
  /// [members]: after those `WingJoin` listed, first in a wing they started.
  /// `null` when the journal does not tell.
  final int? ownPlace;

  /// The wing symbol of [name] (0 to 3: hexagon, cross, diamond, triangle),
  /// or of the player for `null`, by the order of joining - an estimate: the
  /// game gives the symbols by wing slot, which the journal does not tell.
  /// `null` where even the order is not known.
  int? symbolOf([final String? name]) {
    final own = ownPlace;
    if (!membersKnown || own == null) return null;
    if (name == null) return own < 4 ? own : null;
    final i = members.indexOf(name);
    if (i < 0) return null;
    final place = i < own ? i : i + 1;
    return place < 4 ? place : null;
  }

  /// Whether the journal told who is in the wing. Not when the player joined
  /// before the log E.D.N.A. reads began: then only Status.json knows that
  /// there is a wing, and [members] holds just those who joined since.
  final bool membersKnown;

  /// When [name] last wrote in the wing channel, `null` if not since joining.
  DateTime? lastHeard(final String name) {
    for (final e in activity.reversed) {
      if (e.kind == 'message' && e.name == name) return e.at;
    }
    return null;
  }

  /// The other commanders of the wing.
  final List<String> members;

  /// Commanders invited by the player who did not join (yet).
  final List<String> invited;

  /// The newest last.
  final List<WingEntry> activity;

  /// When the player joined the wing.
  final DateTime? since;

  Map<String, Object?> toJson() => {
    'members': members,
    'invited': invited,
    'activity': [for (final e in activity) e.toJson()],
    if (since != null) 'since': since!.toIso8601String(),
    if (!membersKnown) 'membersKnown': false,
    'ownPlace': ?ownPlace,
  };

  static Wing? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    List<String> names(final Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is String) e,
    ];
    return Wing(
      members: names(json['members']),
      invited: names(json['invited']),
      activity: [
        if (json['activity'] is List)
          for (final e in json['activity'] as List) ?WingEntry.tryFromJson(e),
      ],
      since: DateTime.tryParse('${json['since']}'),
      membersKnown: json['membersKnown'] != false,
      ownPlace: (json['ownPlace'] as num?)?.toInt(),
    );
  }
}

/// What the player journal says about the wing of the player: `WingJoin`
/// (with the commanders already in it), `WingAdd`, `WingInvite`, `WingLeave`,
/// and the chat in the `wing` channel (`ReceiveText`, `SendText`).
///
/// The journal does not tell when *another* commander leaves a wing; such a
/// commander stays in the list until the player leaves, too.
///
/// The `InWing` flag of Status.json corrects the journal, see [applyStatus]:
/// it knows of a wing joined before the log began, and of a wing which ended
/// without `WingLeave`.
class WingTracker {
  static const int maxActivity = 100;

  /// How long after a wing event of the journal Status.json is not believed
  /// about the wing.
  static const Duration statusGrace = Duration(seconds: 10);

  bool _inWing = false;
  bool _membersKnown = true;

  /// When the last wing event of the journal happened.
  DateTime? _lastWingEvent;
  DateTime? _since;
  int? _ownPlace;
  final List<String> _members = [];
  final List<String> _invited = [];
  final List<WingEntry> _activity = [];

  /// The wing, `null` while the player is not in one.
  Wing? get wing => !_inWing
      ? null
      : Wing(
          members: List.unmodifiable(_members),
          invited: List.unmodifiable(_invited),
          activity: List.unmodifiable(_activity),
          since: _since,
          membersKnown: _membersKnown,
          ownPlace: _ownPlace,
        );

  /// Takes the `InWing` flag of the live Status.json into account; returns
  /// whether the wing changed. Only for a running game: the file of a game
  /// which ended tells nothing.
  bool applyStatus({required final bool inWing, final DateTime? now}) {
    if (inWing == _inWing) return false;
    // The journal and Status.json are written apart: right after a wing
    // event the flag may not have caught up yet.
    final last = _lastWingEvent;
    if (last != null &&
        (now ?? DateTime.now()).difference(last) < statusGrace) {
      return false;
    }
    if (inWing) {
      clear();
      _inWing = true;
      _membersKnown = false;
    } else {
      clear();
    }
    return true;
  }

  Map<String, Object?> toJson() => {
    'wing': ?wing?.toJson(),
    'lastEvent': ?_lastWingEvent?.toIso8601String(),
  };

  void restore(final Object? json) {
    clear();
    final saved = json! as Map;
    _lastWingEvent = DateTime.tryParse('${saved['lastEvent']}');
    final wing = Wing.tryFromJson(saved['wing']);
    if (wing == null) return;
    _inWing = true;
    _membersKnown = wing.membersKnown;
    _since = wing.since;
    _ownPlace = wing.ownPlace;
    _members.addAll(wing.members);
    _invited.addAll(wing.invited);
    _activity.addAll(wing.activity);
  }

  void clear() {
    _inWing = false;
    _membersKnown = true;
    _since = null;
    _ownPlace = null;
    _members.clear();
    _invited.clear();
    _activity.clear();
  }

  /// Takes [event] into account; returns whether the wing changed.
  bool apply(final PlayerJournalEventRecord event) {
    final json = event.rawJson;
    // The time of the event, not of its arrival: a replayed wing event is
    // old, and Status.json is believed at once.
    if (const {'WingJoin', 'WingAdd', 'WingLeave'}.contains(event.event)) {
      _lastWingEvent = event.timestamp;
    }
    switch (event.event) {
      case 'WingJoin':
        clear();
        _inWing = true;
        _since = event.timestamp;
        final others = json['Others'];
        if (others is List) {
          for (final name in others.whereType<String>()) {
            _members.add(name);
          }
        }
        // Those already in the wing joined before the player.
        _ownPlace = _members.length;
        return true;
      case 'WingAdd':
        final name = json['Name'];
        if (name is! String) return false;
        // Somebody joined a wing the journal did not see the player join:
        // the player started it, unless it was joined before the log began.
        if (!_inWing) _ownPlace = 0;
        _inWing = true;
        _since ??= event.timestamp;
        if (!_members.contains(name)) _members.add(name);
        _invited.remove(name);
        _log(WingEntry(kind: 'joined', at: event.timestamp, name: name));
        return true;
      case 'WingInvite':
        final name = json['Name'];
        if (name is! String || !_inWing || _invited.contains(name)) {
          return false;
        }
        _invited.add(name);
        _log(WingEntry(kind: 'invited', at: event.timestamp, name: name));
        return true;
      case 'WingLeave' || 'LoadGame' || 'Shutdown':
        if (!_inWing) return false;
        clear();
        return true;
      case 'ReceiveText' when json['Channel'] == 'wing' && _inWing:
        final raw = json['From'];
        final text = json['Message_Localised'] ?? json['Message'];
        if (raw is! String || text is! String) return false;
        final from = cleanCommanderName(raw);
        _log(
          WingEntry(
            kind: 'message',
            at: event.timestamp,
            name: from,
            text: text,
          ),
        );
        return true;
      case 'SendText' when json['To'] == 'wing' && _inWing:
        final text = json['Message'];
        if (text is! String) return false;
        _log(
          WingEntry(kind: 'sent', at: event.timestamp, name: 'You', text: text),
        );
        return true;
    }
    return false;
  }

  void _log(final WingEntry entry) {
    _activity.add(entry);
    if (_activity.length > maxActivity) _activity.removeAt(0);
  }
}
