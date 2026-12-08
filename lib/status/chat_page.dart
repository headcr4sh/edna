import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show commsFilter;
import 'package:edna/status/commander_details_page.dart';
import 'package:edna/status/session_storage.dart';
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
  void initState() {
    super.initState();
    commsFilter.addListener(_onFilter);
    _takeFilter();
  }

  @override
  void dispose() {
    commsFilter.removeListener(_onFilter);
    _search.dispose();
    super.dispose();
  }

  /// Shows what a commander said, as another page asked, see [commsFilter].
  void _onFilter() {
    if (_takeFilter()) setState(() {});
  }

  /// Takes the name of [commsFilter] into the search; returns whether there
  /// was one.
  bool _takeFilter() {
    final name = commsFilter.value;
    if (name == null) return false;
    commsFilter.value = null;
    _search.text = name;
    _hidden.clear();
    return true;
  }

  Future<CommanderInfo> _info(final String name) =>
      _commanders.putIfAbsent(name, () => _directory.lookup(name));

  /// Opens what is known of the commander [name]; coming back with "show in
  /// comms" the chat shows what they said.
  Future<void> _open(final String name) async {
    final back = await openCommanderDetails(
      context,
      name,
      directory: _directory,
    );
    if (back == null || !mounted) return;
    setState(() {
      _search.text = back.name;
      _hidden.clear();
    });
  }

  /// Asks for the name of a commander and opens what EDSM knows about them.
  Future<void> _lookUp() async {
    final name = await showDialog<String>(
      context: context,
      builder: (final context) => const _LookupDialog(),
    );
    final cleaned = name == null ? '' : cleanCommanderName(name).trim();
    if (cleaned.isEmpty || !mounted) return;
    await _open(cleaned);
  }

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
          child: Row(
            children: [
              Expanded(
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
              IconButton(
                key: const ValueKey('lookup-commander'),
                tooltip: tr('Look up a commander'),
                icon: const Icon(Icons.person_search),
                onPressed: _lookUp,
              ),
            ],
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
                      _Bubble(message: shown[i], info: _info, open: _open),
                ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.info,
    required this.open,
  });

  final ChatMessage message;
  final Future<CommanderInfo> Function(String name) info;

  /// Opens the details of a commander.
  final void Function(String name) open;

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
                _CommanderLink(
                  name: m.commander ?? (m.own ? m.to : null),
                  open: open,
                  child: Row(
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

/// The head of a message: opens the details of the commander [name] - the one
/// who wrote it, or the one it was written to - if there is one.
class _CommanderLink extends StatelessWidget {
  const _CommanderLink({
    required this.name,
    required this.open,
    required this.child,
  });

  final String? name;
  final void Function(String name) open;
  final Widget child;

  @override
  Widget build(final BuildContext context) {
    final n = name;
    if (n == null) return child;
    return Tooltip(
      message: tr('Commander details'),
      child: InkWell(
        key: ValueKey('cmdr-$n'),
        borderRadius: BorderRadius.circular(4),
        onTap: () => open(n),
        child: child,
      ),
    );
  }
}

/// Asks for the name of a commander. Its own state: the field is still shown
/// while the dialog fades out, after `showDialog` returned.
class _LookupDialog extends StatefulWidget {
  const _LookupDialog();

  @override
  State<_LookupDialog> createState() => _LookupDialogState();
}

class _LookupDialogState extends State<_LookupDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => AlertDialog(
    title: Text(tr('Look up a commander')),
    content: TextField(
      key: const ValueKey('lookup-name'),
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(hintText: tr('Name of the commander')),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancel')),
      ),
      FilledButton(
        key: const ValueKey('lookup-go'),
        onPressed: () => Navigator.pop(context, _controller.text),
        child: Text(tr('Look up')),
      ),
    ],
  );
}
