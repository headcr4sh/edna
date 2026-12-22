import 'dart:async';

import 'package:edna/community/community_goals.dart';
import 'package:edna/frontier/capi_model.dart' show CapiGoal;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/missions/mission_model.dart' show formatRemaining;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// The community goals the player joined, from the session: those of the
/// journal, and those only the Frontier Companion API told of. Nothing while
/// there are none.
class SessionCommunityGoals extends StatelessWidget {
  const SessionCommunityGoals({super.key});

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: SessionStorage(),
    builder: (final context, _) {
      final session = SessionStorage();
      final goals = joinedGoals(
        session.communityGoals,
        session.capi?.goals ?? const [],
      );
      return goals.isEmpty
          ? const SizedBox.shrink()
          : CommunityGoalsPanel(goals: goals);
    },
  );
}

/// The goals of the [journal], which tells more of each, and those of the
/// [companion] API the journal does not know, told apart by their title: the
/// API gives no id E.D.N.A. knows of.
List<CommunityGoal> joinedGoals(
  final List<CommunityGoal> journal,
  final List<CapiGoal> companion,
) {
  final titles = {for (final g in journal) g.title.toLowerCase()};
  return [
    ...journal,
    for (final (i, g) in companion.indexed)
      if (titles.add(g.title.toLowerCase()))
        CommunityGoal(
          // Only tells the goals of the panel apart.
          id: -1 - i,
          title: g.title,
          system: g.system,
          market: g.station,
          expiry: g.expiry,
          tier: g.tier,
          contribution: g.contribution,
          percentile: g.percentile,
        ),
  ];
}

/// Progress, tier and time left of the community goals the player joined,
/// see `CommunityGoalTracker`.
class CommunityGoalsPanel extends StatefulWidget {
  const CommunityGoalsPanel({super.key, required this.goals, this.now});

  final List<CommunityGoal> goals;

  /// The time the countdowns are counted from, for tests; else the clock.
  final DateTime Function()? now;

  @override
  State<CommunityGoalsPanel> createState() => _CommunityGoalsPanelState();
}

class _CommunityGoalsPanelState extends State<CommunityGoalsPanel> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final now = (widget.now ?? DateTime.now)();
    return EdnaPanel(
      key: const ValueKey('community-goals'),
      title: tr('Your community goals'),
      children: [for (final g in widget.goals) _GoalTile(goal: g, now: now)],
    );
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({required this.goal, required this.now});

  final CommunityGoal goal;
  final DateTime now;

  @override
  Widget build(final BuildContext context) {
    final g = goal;
    final remaining = g.remaining(now);
    final left = g.complete
        ? tr('Completed')
        : remaining == null
        ? null
        : remaining == Duration.zero
        ? tr('Ended')
        : formatRemaining(remaining);
    final topTier = tierNumber(g.topTier);
    return Padding(
      key: ValueKey('community-goal-${g.id}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  g.title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (left != null)
                Text(
                  left,
                  key: ValueKey('community-goal-left-${g.id}'),
                  style: TextStyle(
                    color: g.complete ? EdnaTheme.ok : EdnaTheme.orange,
                  ),
                ),
            ],
          ),
          Text(
            [?g.market, ?g.system].join(' · '),
            style: TextStyle(color: EdnaTheme.label),
          ),
          if (g.tier != null && topTier != null && topTier > 0) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: (g.tier! / topTier).clamp(0, 1).toDouble(),
              color: EdnaTheme.orange,
            ),
          ],
          const SizedBox(height: 4),
          Text(
            [
              if (g.tier != null)
                topTier == null
                    ? tr('tier {tier}', {'tier': '${g.tier}'})
                    : tr('tier {tier} of {top}', {
                        'tier': '${g.tier}',
                        'top': '$topTier',
                      }),
              if (g.contribution != null)
                tr('your contribution {n}', {
                  'n': formatNumber(g.contribution!),
                }),
              if (g.inTopRank)
                tr('in the top {n}', {'n': '${g.topRankSize ?? ''}'})
              else if (g.percentile != null)
                tr('top {n} %', {'n': '${g.percentile}'}),
              if (g.bonus != null)
                tr('reward {credits}', {'credits': formatCredits(g.bonus!)}),
            ].join(' · '),
          ),
        ],
      ),
    );
  }
}
