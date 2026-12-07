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
  });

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
          for (final e in json['activity'] as List)
            if (WingEntry.tryFromJson(e) case final entry?) entry,
      ],
      since: DateTime.tryParse('${json['since']}'),
    );
  }
}

/// What the player journal says about the wing of the player: `WingJoin`
/// (with the commanders already in it), `WingAdd`, `WingInvite`, `WingLeave`,
/// and the chat in the `wing` channel (`ReceiveText`, `SendText`).
///
/// The journal does not tell when *another* commander leaves a wing; such a
/// commander stays in the list until the player leaves, too.
class WingTracker {
  static const int maxActivity = 100;

  bool _inWing = false;
  DateTime? _since;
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
        );

  void clear() {
    _inWing = false;
    _since = null;
    _members.clear();
    _invited.clear();
    _activity.clear();
  }

  /// Takes [event] into account; returns whether the wing changed.
  bool apply(final PlayerJournalEventRecord event) {
    final json = event.rawJson;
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
        return true;
      case 'WingAdd':
        final name = json['Name'];
        if (name is! String) return false;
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
        final from = json['From_Localised'] ?? json['From'];
        final text = json['Message_Localised'] ?? json['Message'];
        if (from is! String || text is! String) return false;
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
