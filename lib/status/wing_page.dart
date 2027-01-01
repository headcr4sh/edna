import 'package:edna/widgets/session_builder.dart';
import 'package:edna/l10n/dates.dart';
import 'dart:math' as math;

import 'package:edna/chat/commander_info.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showMessagesInComms;
import 'package:edna/status/commander_details_page.dart';
import 'package:edna/l10n/numbers.dart' show formatLightYears;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/wing/wing_model.dart';
import 'package:material_ui/material_ui.dart';

/// The wing the player is in: who flies with them, what EDSM knows about
/// them, and what was said. Says so while there is none.
class WingPage extends StatelessWidget {
  const WingPage({super.key});

  @override
  Widget build(final BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SessionBuilder(
        shows: (s) => [s.isLoading, s.wing, s.galaxyMap],
        builder: (final context, session) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          final wing = session.wing;
          if (wing == null) {
            return Center(child: Text(tr('You are not in a wing.')));
          }
          return WingView(wing: wing);
        },
      ),
    );
  }
}

class WingView extends StatefulWidget {
  const WingView({super.key, required this.wing, this.directory});

  final Wing wing;

  /// Where the commanders are looked up, EDSM by default.
  final CommanderDirectory? directory;

  @override
  State<WingView> createState() => _WingViewState();
}

class _WingViewState extends State<WingView> {
  late final CommanderDirectory _directory =
      widget.directory ?? CommanderDirectory();

  // Asked once per commander while the page is open; `CommanderDirectory`
  // caches the answers beyond that.
  final Map<String, Future<CommanderInfo>> _infos = {};
  final Map<String, Future<CommanderPosition?>> _positions = {};

  Future<CommanderInfo> _info(final String name) =>
      _infos.putIfAbsent(name, () => _directory.lookup(name));

  Future<CommanderPosition?> _position(final String name) =>
      _positions.putIfAbsent(name, () => _directory.position(name));

  /// Opens the commander [name]; "show in comms" there goes on to the comms
  /// page, filtered to them.
  Future<void> _open(final String name) async {
    final back = await openCommanderDetails(
      context,
      name,
      directory: _directory,
    );
    if (back != null) showMessagesInComms(back.name);
  }

  @override
  Widget build(final BuildContext context) {
    final wing = widget.wing;
    final text = Theme.of(context).textTheme;
    final since = wing.since;
    final own = wing.symbolOf();
    return ListView(
      key: const PageStorageKey('wing'),
      padding: const EdgeInsets.all(12),
      children: [
        EdnaPanel(
          title: tr('Wing members ({count})', {'count': wing.members.length}),
          trailing: since == null && own == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (since != null)
                      Text(
                        tr('since {time}', {'time': _hhmm(since)}),
                        style: text.bodySmall?.copyWith(color: EdnaTheme.label),
                      ),
                    if (own != null) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: tr('Your wing symbol'),
                        child: WingSymbol(own, size: 24),
                      ),
                    ],
                  ],
                ),
          children: [
            if (!wing.membersKnown)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  tr(
                    'You joined this wing before E.D.N.A. started reading '
                    'the journal: only commanders who joined since are '
                    'listed.',
                  ),
                  style: text.bodySmall?.copyWith(color: EdnaTheme.label),
                ),
              ),
            if (wing.members.isEmpty)
              Text(tr('Nobody else in the wing yet.'), style: text.bodySmall),
            for (final name in wing.members)
              _MemberTile(
                key: ValueKey('member-$name'),
                name: name,
                info: _info(name),
                position: _position(name),
                lastHeard: wing.lastHeard(name),
                symbol: wing.symbolOf(name),
                onTap: () => _open(name),
              ),
            if (own != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  tr(
                    'The symbols follow the order in which the wing was '
                    'joined; the game may give other ones. Wing icons by '
                    'CMDR SpyTec, EDAssets.',
                  ),
                  key: const ValueKey('wing-symbols-note'),
                  style: text.bodySmall?.copyWith(color: EdnaTheme.label),
                ),
              ),
          ],
        ),
        if (wing.invited.isNotEmpty)
          EdnaPanel(
            title: tr('Invited'),
            children: [
              for (final name in wing.invited)
                ListTile(
                  key: ValueKey('invited-$name'),
                  dense: true,
                  leading: const Icon(Icons.hourglass_empty),
                  title: Text(tr('CMDR {name}', {'name': name})),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(name),
                ),
            ],
          ),
        EdnaPanel(
          title: tr('Wing channel'),
          children: [
            if (wing.activity.isEmpty)
              Text(tr('Nothing happened yet.'), style: text.bodySmall),
            for (final e in wing.activity.reversed)
              _EntryTile(entry: e, onOpen: _open),
          ],
        ),
      ],
    );
  }
}

String _hhmm(final DateTime t) => formatClock(t);

/// A wing symbol as the game shows it: hexagon, cross, diamond or triangle
/// ([index] 0 to 3) in a ring - the fan-made icons of EDAssets by CMDR
/// SpyTec, without the gauge below them (`assets/wing/`).
class WingSymbol extends StatelessWidget {
  const WingSymbol(this.index, {super.key, this.size = 40});

  final int index;
  final double size;

  @override
  Widget build(final BuildContext context) => Image.asset(
    'assets/wing/wing_${index + 1}.png',
    key: ValueKey('wing-symbol-$index'),
    width: size,
    height: size,
    semanticLabel: tr('Wing symbol {n}', {'n': index + 1}),
  );
}

/// A wing mate: the top ranks EDSM knows, where they were last seen and how
/// far that is; tapping opens all there is, see `CommanderDetailsPage`.
class _MemberTile extends StatelessWidget {
  const _MemberTile({
    super.key,
    required this.name,
    required this.info,
    required this.position,
    required this.onTap,
    this.lastHeard,
    this.symbol,
  });

  final String name;

  /// The wing symbol, see `Wing.symbolOf`.
  final int? symbol;
  final Future<CommanderInfo> info;
  final Future<CommanderPosition?> position;
  final DateTime? lastHeard;
  final VoidCallback onTap;

  @override
  Widget build(final BuildContext context) {
    final small = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: EdnaTheme.label);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: switch (symbol) {
        final i? => WingSymbol(i),
        null => Icon(Icons.person, color: EdnaTheme.orange),
      },
      title: Text(tr('CMDR {name}', {'name': name})),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<CommanderInfo>(
            future: info,
            builder: (context, snapshot) {
              final data = snapshot.data;
              if (data == null || data.isEmpty) return const SizedBox.shrink();
              final ranks = [
                for (final d in const ['Combat', 'Trade', 'Explore'])
                  if (data.ranks[d] case final rank?) '${tr(d)}: $rank',
              ];
              return Text(
                ranks.join(' · '),
                key: ValueKey('ranks-$name'),
                style: small,
              );
            },
          ),
          FutureBuilder<CommanderPosition?>(
            future: position,
            builder: (context, snapshot) {
              final p = snapshot.data;
              if (p == null) return const SizedBox.shrink();
              final here = SessionStorage().galaxyMap?.current;
              final distance =
                  here == null || p.x == null || p.y == null || p.z == null
                  ? null
                  : math.sqrt(
                      math.pow(here.x - p.x!, 2) +
                          math.pow(here.y - p.y!, 2) +
                          math.pow(here.z - p.z!, 2),
                    );
              return Text(
                [
                  p.system,
                  if (distance != null) formatLightYears(distance),
                ].join(' · '),
                key: ValueKey('position-$name'),
                style: small,
              );
            },
          ),
          if (lastHeard != null)
            Text(
              tr('Last heard {time}', {'time': _hhmm(lastHeard!)}),
              style: small,
            ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onOpen});

  final WingEntry entry;
  final void Function(String name) onOpen;

  @override
  Widget build(final BuildContext context) {
    final time = _hhmm(entry.at);
    final own = entry.kind == 'sent';
    final line = switch (entry.kind) {
      'joined' => tr('CMDR {name} joined the wing', {'name': entry.name}),
      'invited' => tr('CMDR {name} was invited', {'name': entry.name}),
      _ => '${own ? tr('You') : entry.name}: ${entry.text ?? ''}',
    };
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        '$time  $line',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontStyle: entry.kind == 'message' || own
              ? FontStyle.normal
              : FontStyle.italic,
        ),
      ),
    );
    if (own) return row;
    return InkWell(
      key: ValueKey('entry-${entry.kind}-${entry.name}-${entry.at}'),
      onTap: () => onOpen(entry.name),
      child: row,
    );
  }
}
