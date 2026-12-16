import 'dart:async';

import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/missions/mission_model.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The missions of the player, by destination, with the time left of each.
class MissionsPage extends StatelessWidget {
  const MissionsPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          return MissionsView(
            missions: session.missions,
            onShowSystem: showSystemOnGalaxyMap,
          );
        },
      ),
    );
  }
}

class MissionsView extends StatefulWidget {
  const MissionsView({
    super.key,
    required this.missions,
    this.onShowSystem,
    this.now,
  });

  final List<Mission> missions;

  /// Opens a destination on the galaxy map; `null` shows no link.
  final void Function(String system)? onShowSystem;

  /// The clock, for tests.
  final DateTime Function()? now;

  @override
  State<MissionsView> createState() => _MissionsViewState();
}

class _MissionsViewState extends State<MissionsView> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // The countdown runs here, not on the server: game states are only sent
    // when something changed.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final now = (widget.now ?? DateTime.now)();
    final missions = widget.missions;
    if (missions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr('No missions. Missions you accept show up here.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: EdnaTheme.label),
          ),
        ),
      );
    }
    // By destination, the destination with the mission running out first
    // first - the missions come sorted so.
    final groups = <String, List<Mission>>{};
    for (final m in missions) {
      groups.putIfAbsent(m.destinationSystem ?? '', () => []).add(m);
    }
    final total = missions
        .where((m) => m.state != MissionState.failed)
        .fold<int>(0, (sum, m) => sum + (m.reward ?? 0));
    return ListView(
      key: const PageStorageKey('missions'),
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 4),
          child: Text(
            tr('{count} missions · {credits}', {
              'count': missions.length,
              'credits': formatCredits(total),
            }),
            style: TextStyle(color: EdnaTheme.label),
          ),
        ),
        for (final MapEntry(key: system, value: list) in groups.entries)
          EdnaPanel(
            title: system.isEmpty ? tr('No destination known') : system,
            trailing: system.isEmpty || widget.onShowSystem == null
                ? null
                : IconButton(
                    key: ValueKey('show-$system'),
                    visualDensity: VisualDensity.compact,
                    tooltip: tr('Show on the galaxy map'),
                    icon: Icon(Icons.blur_circular, color: EdnaTheme.orange),
                    onPressed: () => widget.onShowSystem!(system),
                  ),
            children: [
              for (final m in list) _MissionTile(mission: m, now: now),
            ],
          ),
      ],
    );
  }
}

class _MissionTile extends StatelessWidget {
  const _MissionTile({required this.mission, required this.now});

  final Mission mission;
  final DateTime now;

  @override
  Widget build(final BuildContext context) {
    final m = mission;
    final remaining = m.remaining(now);
    final left = remaining == null ? null : formatRemaining(remaining);
    final (stateText, stateColor) = switch (m.state) {
      MissionState.failed => (tr('Failed'), EdnaTheme.danger),
      MissionState.complete => (tr('Complete'), EdnaTheme.ok),
      _ when m.redirected => (tr('Hand in'), EdnaTheme.ok),
      _ when remaining != null && left == null => (
        tr('Expired'),
        EdnaTheme.danger,
      ),
      _ => (null, null),
    };
    final urgent = remaining != null && remaining < const Duration(hours: 1);
    final details = [
      if (m.destinationStation != null) m.destinationStation!,
      if (m.destinationSettlement != null) m.destinationSettlement!,
      if (m.commodity != null && m.count != null)
        m.delivered == null
            ? tr('{count} t {commodity}', {
                'count': m.count,
                'commodity': m.commodity,
              })
            : tr('{delivered} of {count} t {commodity}', {
                'delivered': m.delivered,
                'count': m.count,
                'commodity': m.commodity,
              }),
      if (m.passengers != null)
        tr('{count} passengers', {'count': m.passengers}) +
            (m.vip ? ' · VIP' : '') +
            (m.wanted ? ' · ${tr('wanted')}' : ''),
      if (m.target != null && m.killCount != null)
        '${m.killCount} × ${m.target}'
      else if (m.target != null)
        m.target!,
      if (m.redirected &&
          m.destinationStation == null &&
          m.originStation != null)
        m.originStation!,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        m.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (m.wing) ...[
                      const SizedBox(width: 6),
                      _Badge(text: tr('Wing'), color: EdnaTheme.orange),
                    ],
                    if (stateText != null) ...[
                      const SizedBox(width: 6),
                      _Badge(text: stateText, color: stateColor!),
                    ],
                  ],
                ),
                if (details.isNotEmpty)
                  Text(
                    details.join(' · '),
                    style: TextStyle(
                      color: EdnaTheme.label,
                      fontSize: EdnaTheme.fontBody,
                    ),
                  ),
                if (m.faction != null)
                  Text(
                    m.faction!,
                    style: TextStyle(
                      color: EdnaTheme.label,
                      fontSize: EdnaTheme.fontSmall,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (m.reward != null && m.reward! > 0)
                Text(
                  formatCredits(m.reward!),
                  style: EdnaTheme.numbers(color: EdnaTheme.orange),
                ),
              if (left != null && m.state == MissionState.active)
                Text(
                  left,
                  key: ValueKey('left-${m.id}'),
                  style: EdnaTheme.numbers(
                    color: urgent ? EdnaTheme.danger : EdnaTheme.label,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(final BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(border: EdnaTheme.frame(color: color)),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: EdnaTheme.fontSmall),
    ),
  );
}
