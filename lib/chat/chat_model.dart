import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;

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
    this.npc = false,
  });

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

  /// Whether a game character wrote it (police, traders, the system) rather
  /// than a commander.
  final bool npc;

  /// The commander [from] is, or `null` for NPCs and the player themself:
  /// what EDSM can be asked about.
  String? get commander => own || npc ? null : from;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'channel': channel,
    'from': from,
    'text': text,
    if (own) 'own': true,
    if (to != null) 'to': to,
    if (npc) 'npc': true,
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
      to: json['to'] as String?,
      npc: json['npc'] == true,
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
  if (name.toUpperCase().startsWith('CMDR ')) name = name.substring(5);
  return name.trim();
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
        final npc =
            channel == 'npc' ||
            '${json['From']}'.startsWith(r'$') &&
                !'${json['From']}'.contains('#name=');
        message = ChatMessage(
          at: event.timestamp,
          channel: channel,
          from: npc ? rawFrom : cleanCommanderName(rawFrom),
          text: text,
          npc: npc,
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

  static List<ChatMessage> messagesFromJson(final Object? json) => [
    if (json is List)
      for (final m in json)
        if (ChatMessage.tryFromJson(m) case final message?) message,
  ];
}
