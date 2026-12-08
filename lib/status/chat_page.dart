import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/material.dart';

/// The chat of the session as the journal recorded it, with what EDSM knows
/// about the commanders who wrote.
class ChatPage extends StatelessWidget {
  const ChatPage({super.key, this.directory});

  final CommanderDirectory? directory;

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) =>
            ChatView(messages: session.chat, directory: directory),
      ),
    );
  }
}

const _channelNames = {
  'local': 'Local',
  'wing': 'Wing',
  'squadron': 'Squadron',
  'starsystem': 'System',
  'voicechat': 'Voice',
  'friend': 'Friends',
  'player': 'Direct',
  'npc': 'NPC',
  'unknown': 'Other',
};

/// The name of [channel] in the language of the app.
String _channelName(final String channel) {
  final name = _channelNames[channel];
  return name == null ? channel : tr(name);
}

IconData _channelIcon(final String channel) => switch (channel) {
  'local' => Icons.forum_outlined,
  'wing' => Icons.groups,
  'squadron' => Icons.shield_outlined,
  'starsystem' => Icons.public,
  'voicechat' => Icons.mic_none,
  'friend' => Icons.people_outline,
  'player' => Icons.mail_outline,
  'npc' => Icons.smart_toy_outlined,
  _ => Icons.chat_bubble_outline,
};

class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.messages, this.directory});

  final List<ChatMessage> messages;
  final CommanderDirectory? directory;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  late final CommanderDirectory _directory =
      widget.directory ?? CommanderDirectory();
  final Map<String, Future<CommanderInfo>> _commanders = {};
  final Set<String> _hidden = {};
  final _search = TextEditingController();
  bool _npcs = true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<CommanderInfo> _info(final String name) =>
      _commanders.putIfAbsent(name, () => _directory.lookup(name));

  @override
  Widget build(final BuildContext context) {
    final channels = {for (final m in widget.messages) m.channel}.toList()
      ..sort();
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final m in widget.messages.reversed)
        if (!_hidden.contains(m.channel) &&
            (_npcs || !m.npc) &&
            (query.isEmpty ||
                m.text.toLowerCase().contains(query) ||
                m.from.toLowerCase().contains(query)))
          m,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            key: const ValueKey('chat-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: tr('Search messages and commanders'),
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        if (channels.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final channel in channels)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      key: ValueKey('channel-$channel'),
                      avatar: Icon(_channelIcon(channel), size: 16),
                      label: Text(_channelName(channel)),
                      selected: !_hidden.contains(channel),
                      onSelected: (on) => setState(
                        () =>
                            on ? _hidden.remove(channel) : _hidden.add(channel),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    key: const ValueKey('channel-npcs'),
                    avatar: const Icon(Icons.smart_toy_outlined, size: 16),
                    label: Text(tr('NPCs')),
                    selected: _npcs,
                    onSelected: (on) => setState(() => _npcs = on),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: Text(
                    widget.messages.isEmpty
                        ? tr('Nothing has been said in this session yet.')
                        : tr('No message matches.'),
                  ),
                )
              : ListView.builder(
                  key: const PageStorageKey('comms'),
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: shown.length,
                  itemBuilder: (context, i) =>
                      _Bubble(message: shown[i], info: _info),
                ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.info});

  final ChatMessage message;
  final Future<CommanderInfo> Function(String name) info;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final m = message;
    final time =
        '${m.at.toLocal().hour.toString().padLeft(2, '0')}:'
        '${m.at.toLocal().minute.toString().padLeft(2, '0')}';
    return Align(
      alignment: m.own ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          color: m.own
              ? scheme.primaryContainer
              : m.npc
              ? scheme.surfaceContainerLow
              : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_channelIcon(m.channel), size: 14),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        m.own && m.to != null
                            ? tr('You → CMDR {name}', {'name': m.to})
                            : m.own
                            ? tr(m.from)
                            : m.npc
                            ? m.from
                            : tr('CMDR {name}', {'name': m.from}),
                        style: theme.textTheme.labelLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_channelName(m.channel)} · $time',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                if (m.commander case final name?)
                  FutureBuilder<CommanderInfo>(
                    future: info(name),
                    builder: (context, snapshot) {
                      final data = snapshot.data;
                      if (data == null || data.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            for (final d in CommanderInfo.disciplines)
                              if (data.ranks[d] case final rank?)
                                if (const {
                                  'Combat',
                                  'Trade',
                                  'Explore',
                                  'Exobiologist',
                                }.contains(d))
                                  Text(
                                    '${tr(d)}: $rank',
                                    key: ValueKey('rank-$name-$d'),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.primary,
                                    ),
                                  ),
                          ],
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 6),
                SelectableText(
                  m.text,
                  style: m.npc
                      ? const TextStyle(fontStyle: FontStyle.italic)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
