import 'package:edna/hostile/gankers_org.dart' show gankersOrgUrl;
import 'package:edna/l10n/dates.dart';
import 'dart:math' as math;

import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/l10n/numbers.dart' show formatLightYears;
import 'package:edna/status/hostile_panel.dart' show HostilePanel;
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

/// What the commander details page asks the chat to do when the player leaves
/// it: show the messages of the commander.
final class ShowMessagesOf {
  const ShowMessagesOf(this.name);

  final String name;
}

/// Opens the details of the commander [name]; the chat gets back what
/// [CommanderDetailsPage] returns.
Future<ShowMessagesOf?> openCommanderDetails(
  final BuildContext context,
  final String name, {
  final CommanderDirectory? directory,
}) => Navigator.of(context).push<ShowMessagesOf>(
  MaterialPageRoute(
    builder: (_) => CommanderDetailsPage(name: name, directory: directory),
  ),
);

/// What EDSM knows about a commander - ranks and where they were last seen -
/// and what they said in this session. Back goes to the chat, where it was.
class CommanderDetailsPage extends StatefulWidget {
  const CommanderDetailsPage({super.key, required this.name, this.directory});

  final String name;
  final CommanderDirectory? directory;

  @override
  State<CommanderDetailsPage> createState() => _CommanderDetailsPageState();
}

class _CommanderDetailsPageState extends State<CommanderDetailsPage> {
  late final CommanderDirectory _directory =
      widget.directory ?? CommanderDirectory();
  late final Future<CommanderInfo> _info = _directory.lookup(widget.name);
  late final Future<CommanderPosition?> _position = _directory.position(
    widget.name,
  );

  @override
  Widget build(final BuildContext context) {
    final said = [
      for (final m in SessionStorage().chat.reversed)
        if (m.commander?.toLowerCase() == widget.name.toLowerCase() ||
            (m.own && m.to?.toLowerCase() == widget.name.toLowerCase()))
          m,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('CMDR {name}', {'name': widget.name})),
        actions: [
          // A link for the player to follow, not a look-up: gankers.org asks
          // programs not to read its pages (robots.txt).
          if (gankersOrgUrl(widget.name) case final url?)
            IconButton(
              key: const ValueKey('commander-gankers-org'),
              tooltip: tr('Open at gankers.org'),
              icon: const Icon(Icons.open_in_new),
              onPressed: () => openLink(url),
            ),
        ],
        leading: BackButton(
          key: const ValueKey('commander-back'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // Whether E.D.N.A. counts them as hostile, to be cleared right here.
          ListenableBuilder(
            listenable: SessionStorage(),
            builder: (context, _) {
              final session = SessionStorage();
              final hostile = session.hostiles.hostile(widget.name);
              if (hostile == null) return const SizedBox.shrink();
              return HostilePanel(
                hostile: hostile,
                nearby: session.hostiles
                    .inRange(DateTime.now())
                    .contains(hostile),
              );
            },
          ),
          EdnaPanel(
            title: tr('Ranks'),
            children: [
              FutureBuilder<CommanderInfo>(
                future: _info,
                builder: (context, snapshot) {
                  final info = snapshot.data;
                  if (info == null) return const _Loading();
                  if (info.isEmpty) {
                    return _Note(
                      tr(
                        'EDSM knows nothing about this commander, or the '
                        'profile is private.',
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final d in CommanderInfo.disciplines)
                        if (info.ranks[d] case final rank?)
                          _RankRow(
                            discipline: tr(d),
                            rank: rank,
                            progress: info.progress[d],
                          ),
                    ],
                  );
                },
              ),
            ],
          ),
          EdnaPanel(
            title: tr('Last known position'),
            children: [
              FutureBuilder<CommanderPosition?>(
                future: _position,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const _Loading();
                  }
                  final p = snapshot.data;
                  if (p == null) {
                    return _Note(
                      tr('The commander does not share their position.'),
                    );
                  }
                  return _PositionView(position: p);
                },
              ),
            ],
          ),
          EdnaPanel(
            title: tr('Messages this session'),
            trailing: said.isEmpty
                ? null
                : TextButton(
                    key: const ValueKey('show-messages'),
                    onPressed: () =>
                        Navigator.of(context).pop(ShowMessagesOf(widget.name)),
                    child: Text(tr('Show in comms')),
                  ),
            children: [
              if (said.isEmpty) _Note(tr('Nothing said in this session.')),
              for (final m in said.take(20)) _SaidLine(message: m),
            ],
          ),
        ],
      ),
    );
  }
}

class _PositionView extends StatelessWidget {
  const _PositionView({required this.position});

  final CommanderPosition position;

  @override
  Widget build(final BuildContext context) {
    final p = position;
    final here = SessionStorage().galaxyMap?.current;
    final distance = here == null || p.x == null || p.y == null || p.z == null
        ? null
        : math.sqrt(
            math.pow(here.x - p.x!, 2) +
                math.pow(here.y - p.y!, 2) +
                math.pow(here.z - p.z!, 2),
          );
    final at = p.at;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                [p.system, ?p.station].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              key: const ValueKey('commander-on-map'),
              tooltip: tr('Show on the galaxy map'),
              icon: Icon(Icons.blur_circular, color: EdnaTheme.orange),
              onPressed: () {
                // Out of the details first: the map is a page of the app.
                Navigator.of(context).pop();
                showSystemOnGalaxyMap(p.system);
              },
            ),
          ],
        ),
        if (distance != null)
          _Note(
            tr('{distance} from you', {'distance': formatLightYears(distance)}),
          ),
        if (at != null) _Note(tr('Seen {date}', {'date': formatDateTime(at)})),
        if (p.shipType != null) _Note(p.shipType!),
        if (p.profileUrl != null)
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  p.profileUrl!,
                  style: TextStyle(
                    color: EdnaTheme.label,
                    fontSize: EdnaTheme.fontSmall,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Copy'),
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: p.profileUrl!)),
              ),
            ],
          ),
      ],
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.discipline, required this.rank, this.progress});

  final String discipline;
  final String rank;
  final int? progress;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(discipline, style: TextStyle(color: EdnaTheme.label)),
        ),
        Expanded(child: Text(rank)),
        if (progress != null)
          SizedBox(
            width: 90,
            child: LinearProgressIndicator(
              value: progress!.clamp(0, 100) / 100,
              color: EdnaTheme.orange,
              backgroundColor: EdnaTheme.panelBorder,
            ),
          ),
      ],
    ),
  );
}

class _SaidLine extends StatelessWidget {
  const _SaidLine({required this.message});

  final ChatMessage message;

  @override
  Widget build(final BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${formatClock(message.at)}  ',
              style: TextStyle(color: EdnaTheme.label),
            ),
            if (message.own)
              TextSpan(
                text: '${tr('You')}: ',
                style: TextStyle(color: EdnaTheme.label),
              ),
            TextSpan(text: message.text),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(final BuildContext context) => const Padding(
    padding: EdgeInsets.all(8),
    child: Center(child: EliteSpinner(size: 32)),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(final BuildContext context) =>
      Text(text, style: TextStyle(color: EdnaTheme.label));
}
