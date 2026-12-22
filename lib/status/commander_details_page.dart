import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:edna/commander_match.dart' show sameCommander;
import 'package:edna/hostile/gankers_org.dart' show gankersOrgUrl;
import 'package:edna/l10n/dates.dart';

import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/l10n/numbers.dart' show formatLightYears;
import 'package:edna/status/hostile_panel.dart' show HostilePanel;
import 'package:edna/inara/inara_commander.dart' show InaraCommander;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/widgets/pilot_widgets.dart';
import 'package:material_ui/material_ui.dart';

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

/// Another commander, in the looks of the player's own dossier: their picture
/// at Inara, what EDSM knows - ranks and where they were last seen - and what
/// they said in this session. Back goes to the chat, where it was.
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

  /// `null` until there is an answer.
  CommanderInfo? _info;
  ({CommanderPosition? position})? _position;
  InaraCommander? _inara;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInfo());
    unawaited(_loadPosition());
    unawaited(_loadInara());
  }

  // What is kept at once, however old, then what EDSM says now.
  Future<void> _loadInfo() async {
    for (final keptFirst in [true, false]) {
      final info = await _directory.lookup(widget.name, keptFirst: keptFirst);
      if (!mounted) return;
      setState(() => _info = info);
    }
  }

  Future<void> _loadPosition() async {
    for (final keptFirst in [true, false]) {
      final p = await _directory.position(widget.name, keptFirst: keptFirst);
      if (!mounted) return;
      setState(() => _position = (position: p));
    }
  }

  // Shared with the picture in the header: Inara is asked once.
  Future<void> _loadInara() async {
    final inara = await _directory.inara(widget.name);
    if (mounted) setState(() => _inara = inara);
  }

  @override
  Widget build(final BuildContext context) {
    final said = [
      for (final m in SessionStorage().chat.reversed)
        if (sameCommander(m.commander, widget.name) ||
            (m.own && sameCommander(m.to, widget.name)))
          m,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('PILOT DOSSIER')),
        centerTitle: true,
        leading: BackButton(
          key: const ValueKey('commander-back'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PilotHeader(
            name: widget.name,
            directory: _directory,
            facts: [?_positionFact()],
            links: _links(),
          ),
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
          _Panel(
            title: tr('Pilot Ranks'),
            icon: Icons.military_tech,
            padding: EdgeInsets.zero,
            children: [_ranks()],
          ),
          _Panel(
            title: tr('Messages this session'),
            icon: Icons.forum_outlined,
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

  /// The pages of the commander elsewhere, for the player to follow.
  List<PilotLink> _links() {
    final inara = _inara?.url;
    final edsm = Uri.tryParse(_position?.position?.profileUrl ?? '');
    return [
      if (inara != null && inara.isScheme('https') && inara.host == 'inara.cz')
        PilotLink(
          key: const ValueKey('commander-inara'),
          site: 'Inara',
          url: inara,
        ),
      if (edsm != null && edsm.isScheme('https') && edsm.host == 'www.edsm.net')
        PilotLink(
          key: const ValueKey('commander-edsm'),
          site: 'EDSM',
          url: edsm,
        ),
      // Not a look-up: gankers.org asks programs not to read its pages
      // (robots.txt).
      if (gankersOrgUrl(widget.name) case final url?)
        PilotLink(
          key: const ValueKey('commander-gankers-org'),
          site: 'gankers.org',
          url: url,
        ),
    ];
  }

  /// Where they were last seen, `null` until there is an answer.
  PilotFact? _positionFact() {
    final label = tr('Last known position');
    final answer = _position;
    if (answer == null) return null;
    final p = answer.position;
    if (p == null) {
      return PilotFact(
        label: label,
        details: [tr('The commander does not share their position.')],
      );
    }
    final here = SessionStorage().galaxyMap?.current;
    final distance = here == null || p.x == null || p.y == null || p.z == null
        ? null
        : math.sqrt(
            math.pow(here.x - p.x!, 2) +
                math.pow(here.y - p.y!, 2) +
                math.pow(here.z - p.z!, 2),
          );
    return PilotFact(
      label: label,
      value: p.system,
      action: IconButton(
        key: const ValueKey('commander-on-map'),
        tooltip: tr('Show on the galaxy map'),
        style: IconButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size.square(28),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(Icons.blur_circular, size: 20, color: EdnaTheme.orange),
        onPressed: () {
          // Out of the details first: the map is a page of the app.
          Navigator.of(context).pop();
          showSystemOnGalaxyMap(p.system);
        },
      ),
      details: [
        if ([?p.station, ?p.shipType] case final there when there.isNotEmpty)
          there.join(' · '),
        [
          if (distance != null)
            tr('{distance} from you', {'distance': formatLightYears(distance)}),
          if (p.at case final at?)
            tr('Seen {date}', {'date': formatDateTime(at)}),
        ].join(' · '),
      ].where((final line) => line.isNotEmpty).toList(),
    );
  }

  Widget _ranks() {
    final info = _info;
    if (info == null) return const _Loading();
    if (info.isEmpty) {
      return Padding(
        padding: _Panel.inset,
        child: _Note(
          tr(
            'EDSM knows nothing about this commander, or the '
            'profile is private.',
          ),
        ),
      );
    }
    return Gauges([
      for (final kind in RankGauge.order)
        if (info.ranks[kind.journalKey] case final rank?)
          RankGauge(
            key: ValueKey('rank-${kind.name}'),
            kind: kind,
            name: rank,
            progress: info.progress[kind.journalKey],
          ),
    ]);
  }
}

/// A panel as on the page of the player's own commander, with something at
/// the end of its heading.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.icon,
    this.trailing,
    this.padding = inset,
    required this.children,
  });

  final String title;
  final IconData icon;
  final Widget? trailing;

  /// Around the [children].
  final EdgeInsets padding;
  final List<Widget> children;

  static const inset = EdgeInsets.fromLTRB(16, 8, 16, 12);

  @override
  Widget build(final BuildContext context) => EdnaTheme.buildPanel(
    children: [
      EdnaTheme.buildHeader(title, icon, trailing: trailing),
      Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ],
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
    child: Center(child: LateSpinner(size: 32)),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(final BuildContext context) =>
      Text(text, style: TextStyle(color: EdnaTheme.label));
}
