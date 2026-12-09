import 'package:edna/hostile/gankers_org.dart' show gankersOrgUrl;
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/dates.dart';
import 'package:edna/status/hostile_page.dart' show openHostileCommanders;
import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show commsFilter;
import 'package:edna/status/commander_details_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/hud_search.dart';
import 'package:material_ui/material_ui.dart';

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
  final _search = TextEditingController();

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
    setState(() => _search.text = back.name);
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
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final m in widget.messages.reversed)
        if (query.isEmpty ||
            m.text.toLowerCase().contains(query) ||
            m.from.toLowerCase().contains(query))
          m,
    ];
    return Column(
      children: [
        Padding(
          padding: HudSearch.padding,
          child: Row(
            spacing: HudSearch.gap,
            children: [
              Expanded(
                child: HudSearchField(
                  key: const ValueKey('chat-search'),
                  controller: _search,
                  hintText: tr('Search messages and commanders'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              HudToolButton(
                key: const ValueKey('hostile-commanders'),
                tooltip: tr('Hostile commanders'),
                icon: Icons.gpp_maybe_outlined,
                onPressed: () => openHostileCommanders(context),
              ),
              HudToolButton(
                key: const ValueKey('lookup-commander'),
                tooltip: tr('Look up a commander'),
                icon: Icons.person_search,
                onPressed: _lookUp,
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
                  itemBuilder: (context, i) => shown[i].isEvent
                      ? _EventLine(message: shown[i])
                      : _Bubble(message: shown[i], info: _info, open: _open),
                ),
        ),
      ],
    );
  }
}

String _time(final DateTime at) => formatClock(at);

/// What an NPC ship is, in the language of the app.
const _roleNames = {
  'Pirate': 'Pirate',
  'Trader': 'Trader',
  'Smuggler': 'Smuggler',
  'Commuter': 'Commuter',
  'Passenger': 'Passenger ship',
  'CruiseLiner': 'Passenger ship',
  'Miner': 'Miner',
  'Explorer': 'Explorer',
  'Escort': 'Escort',
  'BountyHunter': 'Bounty hunter',
  'Hitman': 'Assassin',
  'Assassin': 'Assassin',
  'Protester': 'Protester',
};

/// Who wrote an NPC message: a station, the authorities, a ship (and what
/// kind), or someone else.
String _kindName(final ChatMessage m) => switch (m.kind) {
  ChatKind.station => tr('Station'),
  ChatKind.authority => tr('Authorities'),
  ChatKind.ship when _roleNames[m.role] != null => tr(_roleNames[m.role]!),
  ChatKind.ship => tr('Ship'),
  _ => tr('NPC'),
};

IconData _kindIcon(final ChatMessage m) => switch (m.kind) {
  ChatKind.station => Icons.apartment,
  ChatKind.authority => Icons.local_police_outlined,
  ChatKind.ship when m.role == 'Pirate' => Icons.dangerous_outlined,
  ChatKind.ship => Icons.rocket_launch_outlined,
  ChatKind.event => Icons.info_outline,
  _ => Icons.smart_toy_outlined,
};

/// What the game tells, not what somebody said: one quiet line across the
/// chat, no bubble.
class _EventLine extends StatelessWidget {
  const _EventLine({required this.message});

  final ChatMessage message;

  @override
  Widget build(final BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: EdnaTheme.label);
    // The text in the middle, as wide as it needs (at most 70 % of the
    // row); the two rules share the rest equally, so that they reach the
    // edges at both sides alike.
    return Padding(
      key: ValueKey('chat-event-${message.at.toIso8601String()}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (final context, final constraints) => Row(
          children: [
            const Expanded(child: Divider(key: ValueKey('chat-event-rule'))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.7,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outline, size: 14, color: EdnaTheme.label),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${message.text} · ${_time(message.at)}',
                        textAlign: TextAlign.center,
                        style: style,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Expanded(child: Divider(key: ValueKey('chat-event-rule'))),
          ],
        ),
      ),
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
    final time = _time(m.at);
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
                  row: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        m.npc ? _kindIcon(m) : _channelIcon(m.channel),
                        size: 14,
                        color: m.role == 'Pirate' ? EdnaTheme.warn : null,
                      ),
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
                        [
                          if (m.npc) _kindName(m) else _channelName(m.channel),
                          time,
                        ].join(' · '),
                        key: ValueKey('chat-kind-${m.kind.name}'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: m.role == 'Pirate' ? EdnaTheme.warn : null,
                        ),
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
///
/// Next to it a small link to the commander's page at gankers.org, see
/// [gankersOrgUrl].
class _CommanderLink extends StatelessWidget {
  const _CommanderLink({
    required this.name,
    required this.open,
    required this.row,
  });

  final String? name;
  final void Function(String name) open;
  final Widget row;

  @override
  Widget build(final BuildContext context) {
    final n = name;
    if (n == null) return row;
    final url = gankersOrgUrl(n);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Tooltip(
            message: tr('Commander details'),
            child: InkWell(
              key: ValueKey('cmdr-$n'),
              borderRadius: BorderRadius.circular(4),
              onTap: () => open(n),
              child: row,
            ),
          ),
        ),
        if (url != null)
          IconButton(
            key: ValueKey('cmdr-gankers-$n'),
            tooltip: tr('Open at gankers.org'),
            icon: const Icon(Icons.open_in_new, size: 14),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            onPressed: () => openLink(url),
          ),
      ],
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
