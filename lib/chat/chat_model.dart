import 'package:edna/commander_match.dart' show bareCommanderName;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;

/// Who - or what - a line of chat is from.
enum ChatKind {
  /// Another commander.
  commander,

  /// The player.
  own,

  /// Not said by anyone: the game tells what happened, e.g. "Entered
  /// Channel: Sol" (`From` empty) or an emote (`From` `$CHAT_System;`).
  event,

  /// A station: its name in `From`, `$STATION_...` messages.
  station,

  /// Police and military ships (`$ShipName_Police_...`, `$Police_...`).
  authority,

  /// Another ship of the game (`$npc_name_decorate:#name=...;`), see
  /// [ChatMessage.role].
  ship,

  /// Any other character of the game.
  npc;

  static ChatKind? tryParse(final Object? name) =>
      ChatKind.values.asNameMap()[name];
}

/// What NPC ships are, by the first part of the key of their messages
/// (`$Pirate_OnStartScanCargo07;`).
const Set<String> npcShipRoles = {
  'Pirate',
  'Trader',
  'Smuggler',
  'Commuter',
  'Passenger',
  'CruiseLiner',
  'Miner',
  'Explorer',
  'Escort',
  'BountyHunter',
  'Hitman',
  'Assassin',
  'Protester',
};

const Set<String> _authorityRoles = {
  'Police',
  'Military',
  'AXMilitary',
  'ATR',
  'Authority',
};

/// One line of chat as the journal records it: `ReceiveText` for what others
/// said and what the game told, `SendText` for what the player wrote.
final class ChatMessage {
  const ChatMessage({
    required this.at,
    required this.channel,
    required this.from,
    required this.text,
    this.own = false,
    this.to,
    final ChatKind? kind,
    this.role,
  }) : kind = kind ?? (own ? ChatKind.own : ChatKind.commander);

  /// Who or what wrote it.
  final ChatKind kind;

  /// What an NPC ship ([ChatKind.ship]) is, one of [npcShipRoles]; `null`
  /// if its messages do not tell.
  final String? role;

  final DateTime at;

  /// `local`, `wing`, `squadron`, `starsystem`, `voicechat`, `friend`,
  /// `player` (direct), `npc` or `unknown`.
  final String channel;

  /// Who wrote it: a commander's name, an NPC's name, or `You`.
  final String from;
  final String text;

  /// Whether the player wrote it.
  final bool own;

  /// For messages of the player: the commander it was sent to directly.
  final String? to;

  /// Whether the game wrote it (stations, ships, police, events) rather
  /// than a commander.
  bool get npc => kind != ChatKind.commander && kind != ChatKind.own;

  /// Whether it tells what happened rather than what somebody said.
  bool get isEvent => kind == ChatKind.event;

  /// The commander [from] is, or `null` for NPCs and the player themself:
  /// what EDSM can be asked about.
  String? get commander => own || npc ? null : from;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'channel': channel,
    'from': from,
    'text': text,
    if (own) 'own': true,
    if (to != null) 'to': to,
    if (npc) 'npc': true,
    'kind': kind.name,
    if (role != null) 'role': role,
  };

  static ChatMessage? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['at']}');
    final channel = json['channel'], from = json['from'], text = json['text'];
    if (at == null ||
        channel is! String ||
        from is! String ||
        text is! String) {
      return null;
    }
    return ChatMessage(
      at: at,
      channel: channel,
      from: from,
      text: text,
      own: json['own'] == true,
      to: json['to'] is String ? json['to'] as String : null,
      // Servers before kinds tell NPCs only.
      kind:
          ChatKind.tryParse(json['kind']) ??
          (json['npc'] == true ? ChatKind.npc : null),
      role: json['role'] is String ? json['role'] as String : null,
    );
  }
}

/// The name of the commander in the `From` field of a `ReceiveText`: the
/// game decorates some names (`$cmdr_decorate:#name=Jameson;`) and the
/// journal of others says `CMDR Jameson`.
String cleanCommanderName(final String raw) {
  var name = raw.trim();
  final decorated = RegExp(r'#name=([^;]+);?').firstMatch(name);
  if (decorated != null) name = decorated.group(1)!;
  return bareCommanderName(name);
}

/// Who wrote a `ReceiveText`, by its raw [from] and [message] (the keys, not
/// the localised texts) and [channel]; and for NPC ships what they are.
(ChatKind, String?) classifyChat({
  required final String from,
  required final String message,
  required final String channel,
}) {
  // `$Pirate_OnStartScanCargo07;` -> Pirate
  final key = RegExp(r'^\$([A-Za-z]+)_').firstMatch(message)?.group(1);
  final npcChannel = channel == 'npc';
  if (from.isEmpty || from == r'$CHAT_System;') return (ChatKind.event, null);
  if (from.startsWith(r'$cmdr_decorate')) return (ChatKind.commander, null);
  if (key == 'STATION' || key == 'DockingChatter') {
    return (ChatKind.station, null);
  }
  if (from.startsWith(r'$ShipName_Police') ||
      from.startsWith(r'$ShipName_Military') ||
      _authorityRoles.contains(key)) {
    return (ChatKind.authority, null);
  }
  if (from.startsWith(r'$npc_name_decorate') ||
      from.startsWith(r'$ShipName_')) {
    return (ChatKind.ship, npcShipRoles.contains(key) ? key : null);
  }
  if (from.startsWith(r'$')) return (ChatKind.npc, null);
  // A plain name on the NPC channel: what talks there without a key for its
  // name is a station.
  if (npcChannel) return (ChatKind.station, null);
  return (ChatKind.commander, null);
}

/// Folds the chat events of the journal into the chat of the session.
class ChatLog {
  static const maxMessages = 300;

  final List<ChatMessage> _messages = [];

  List<ChatMessage> get messages => List.unmodifiable(_messages);

  void clear() => _messages.clear();

  /// Takes [event] into account; returns the message it added, if any.
  ChatMessage? apply(final PlayerJournalEventRecord event) {
    final json = event.rawJson;
    ChatMessage? message;
    switch (event.event) {
      case 'ReceiveText':
        final rawFrom = json['From_Localised'] ?? json['From'];
        final text = json['Message_Localised'] ?? json['Message'];
        if (rawFrom is! String || text is! String || text.isEmpty) return null;
        final channel = json['Channel'] is String
            ? json['Channel'] as String
            : 'unknown';
        final (kind, role) = classifyChat(
          from: '${json['From'] ?? ''}',
          message: '${json['Message'] ?? ''}',
          channel: channel,
        );
        message = ChatMessage(
          at: event.timestamp,
          channel: channel,
          from: kind == ChatKind.commander
              ? cleanCommanderName(rawFrom)
              : rawFrom,
          text: text,
          kind: kind,
          role: role,
        );
      case 'SendText':
        final text = json['Message'];
        final to = json['To'];
        if (text is! String || to is! String || text.isEmpty) return null;
        const channels = {
          'local',
          'wing',
          'squadron',
          'starsystem',
          'voicechat',
          'friend',
          'player',
        };
        message = ChatMessage(
          at: event.timestamp,
          channel: channels.contains(to) ? to : 'player',
          from: 'You',
          text: text,
          own: true,
          to: channels.contains(to) ? null : to,
        );
      default:
        return null;
    }
    _messages.add(message);
    if (_messages.length > maxMessages) _messages.removeAt(0);
    return message;
  }

  List<Object?> toJson() => [for (final m in _messages) m.toJson()];

  void restore(final Object? json) => _messages
    ..clear()
    ..addAll(messagesFromJson(json));

  static List<ChatMessage> messagesFromJson(final Object? json) => [
    if (json is List)
      for (final m in json) ?ChatMessage.tryFromJson(m),
  ];
}
