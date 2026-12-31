import 'package:edna/widgets/session_builder.dart';
import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/commander/commander.dart';
import 'package:edna/commander/statistics.dart';
import 'package:edna/crime/crime_view.dart';
import 'package:edna/earnings/earnings_view.dart';
import 'package:edna/earnings/session_history_view.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/widgets/pilot_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The pilot dossier: who the commander is, what they earned in this session,
/// their vouchers, fines and bounties, their ranks, standing, allegiances, engineers and statistics.
class PilotInformationPage extends StatelessWidget {
  const PilotInformationPage({super.key});

  @override
  Widget build(final BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('PILOT DOSSIER')), centerTitle: true),
      body: SessionBuilder(
        shows: (s) => [
          s.isLoading,
          s.isGameRunning,
          s.cmdr,
          s.commander,
          s.rank,
          s.progress,
          s.statistics,
          s.capi,
          s.earnings,
          s.exploration,
          s.ship,
          s.crime,
        ],
        builder: (final context, session) {
          if (session.isLoading) {
            return EliteSpinner(message: tr('READING THE JOURNAL...'));
          }
          return PilotDossierView(
            commander: session.cmdr ?? _fromRecords(session),
            statistics: session.statistics?.rawJson,
            frontierSquadron: session.capi?.squadron,
            earnings: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EarningsView(
                  earnings: session.earnings,
                  unsoldExploration: session.exploration.unsoldScans,
                  unsoldSince: session.exploration.since,
                  rebuy: session.ship?.rebuy,
                  ended: !session.isGameRunning,
                ),
                SessionHistoryView(
                  fid: session.cmdr?.fid,
                  before: session.earnings.started,
                  modeOf: PilotDossierView.modeName,
                ),
              ],
            ),
            legal: CrimeView(sheet: session.crime),
            directory: CommanderDirectory(),
          );
        },
      ),
    );
  }

  /// What the raw records tell, for servers which do not send the commander.
  static Commander? _fromRecords(final SessionStorage session) {
    final rank = session.rank;
    final progress = session.progress;
    final name = session.commander?.name;
    if (rank == null && name == null) return null;
    final ranks = <RankKind, CommanderRank>{};
    if (rank != null) {
      final values = {
        RankKind.combat: (rank.combat, progress?.combat),
        RankKind.trade: (rank.trade, progress?.trade),
        RankKind.exploration: (rank.explore, progress?.explore),
        RankKind.cqc: (rank.cqc, progress?.cqc),
        RankKind.federation: (rank.federation, progress?.federation),
        RankKind.empire: (rank.empire, progress?.empire),
      };
      for (final e in values.entries) {
        ranks[e.key] = CommanderRank(
          kind: e.key,
          rank: e.value.$1,
          progress: e.value.$2,
        );
      }
    }
    return Commander(name: name, fid: session.commander?.fid, ranks: ranks);
  }
}

/// The dossier of [commander], with the [earnings] of this session and the
/// journal's [statistics] (the document of the `Statistics` event).
class PilotDossierView extends StatelessWidget {
  const PilotDossierView({
    super.key,
    this.commander,
    this.statistics,
    this.earnings,
    this.legal,
    this.frontierSquadron,
    this.directory,
  });

  final Commander? commander;
  final Map<String, dynamic>? statistics;

  /// The squadron the Frontier Companion API names, for when the journal
  /// did not tell one in this session.
  final String? frontierSquadron;

  /// The credits of this session, see [EarningsView].
  final Widget? earnings;

  /// What the commander has to redeem and owes, see [CrimeView].
  final Widget? legal;

  /// Where the profile picture of the commander is looked up; `null` shows
  /// none.
  final CommanderDirectory? directory;

  static String? modeName(final String? mode, final String? group) =>
      switch (mode) {
        null => null,
        'Open' => tr('Open play'),
        'Solo' => tr('Solo'),
        'Group' when group != null => tr('Private group {group}', {
          'group': group,
        }),
        'Group' => tr('Private group'),
        final other => other,
      };

  @override
  Widget build(final BuildContext context) {
    final cmdr = commander ?? const Commander();
    final stats = statistics;
    final ranks = cmdr.ranks;

    final shown = [for (final kind in RankGauge.order) ?ranks[kind]];

    return ListView(
      key: const PageStorageKey('pilot'),
      padding: const EdgeInsets.all(16.0),
      children: [
        PilotHeader(
          name: cmdr.name,
          directory: directory,
          facts: [
            if (cmdr.credits case final credits?)
              PilotFact(
                key: const ValueKey('cmdr-credits'),
                label: tr('Credits'),
                value: formatCredits(credits),
              ),
            if (cmdr.loan case final loan? when loan > 0)
              PilotFact(
                key: const ValueKey('cmdr-loan'),
                label: tr('Loan'),
                value: formatCredits(loan),
              ),
            if (modeName(cmdr.gameMode, cmdr.group) case final mode?)
              PilotFact(
                key: const ValueKey('cmdr-mode'),
                label: tr('Game mode'),
                value: mode,
              ),
          ],
        ),

        ?earnings,

        ?legal,

        // Ranks, those of the navies last
        EdnaTheme.buildPanel(
          children: [
            EdnaTheme.buildHeader(tr('Pilot Ranks'), Icons.military_tech),
            if (shown.isEmpty)
              _Empty(tr('NO RANK DATA RECEIVED YET.'))
            else
              Gauges([
                for (final rank in shown)
                  RankGauge(
                    key: ValueKey('rank-${rank.kind.name}'),
                    kind: rank.kind,
                    name: rank.name,
                    progress: rank.progress ?? 0,
                  ),
              ]),
          ],
        ),

        // Superpower reputation
        if (cmdr.reputation.isNotEmpty)
          EdnaTheme.buildPanel(
            children: [
              EdnaTheme.buildHeader(tr('Superpower Reputation'), Icons.public),
              Gauges([
                for (final e in cmdr.reputation.entries)
                  _ReputationRow(
                    key: ValueKey('reputation-${e.key.name}'),
                    power: e.key,
                    value: e.value,
                  ),
              ]),
            ],
          ),

        if (cmdr.squadron case final squadron?)
          EdnaTheme.buildPanel(
            children: [
              EdnaTheme.buildHeader(tr('Squadron'), Icons.groups),
              _Facts(
                key: const ValueKey('squadron'),
                facts: [
                  (tr('Name'), squadron.name),
                  if (squadron.rankName != null || squadron.rank != null)
                    (
                      tr('Rank'),
                      squadron.rankName ??
                          tr('Rank {rank}', {'rank': squadron.rank}),
                    ),
                  if (squadron.id != null) (tr('ID'), '${squadron.id}'),
                ],
              ),
            ],
          ),

        if (cmdr.squadron == null && frontierSquadron != null)
          EdnaTheme.buildPanel(
            children: [
              EdnaTheme.buildHeader(tr('Squadron'), Icons.groups),
              _Facts(
                key: const ValueKey('squadron-frontier'),
                facts: [
                  (tr('Name'), frontierSquadron!),
                  (tr('Source'), tr('Frontier Companion API')),
                ],
              ),
            ],
          ),

        if (cmdr.engineers.isNotEmpty) _EngineersPanel(commander: cmdr),

        if (stats != null) _PassengersPanel(statistics: stats),

        _StatisticsPanel(statistics: stats),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.all(16.0),
    child: Text(
      text,
      style: const TextStyle(
        color: EdnaTheme.textDisabled,
        fontSize: EdnaTheme.fontSmall,
      ),
    ),
  );
}

class _FactRow extends StatelessWidget {
  const _FactRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: EdnaTheme.textHighEmphasis),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: EdnaTheme.orange,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Facts extends StatelessWidget {
  const _Facts({super.key, required this.facts});

  final List<(String, String)> facts;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Column(
      children: [
        for (final (label, value) in facts)
          _FactRow(label: label, value: value),
      ],
    ),
  );
}

class _ReputationRow extends StatelessWidget {
  const _ReputationRow({super.key, required this.power, required this.value});

  final Superpower power;
  final double value;

  @override
  Widget build(final BuildContext context) {
    final level = ReputationLevel.of(value);
    final color = switch (level) {
      ReputationLevel.hostile || ReputationLevel.unfriendly => EdnaTheme.danger,
      ReputationLevel.neutral => EdnaTheme.orange,
      _ => EdnaTheme.ok,
    };
    return Gauge(
      icon: switch (power) {
        Superpower.federation => Icons.account_balance,
        Superpower.empire => Icons.castle,
        Superpower.alliance => Icons.handshake,
        Superpower.independent => Icons.flag_outlined,
      },
      title: tr(power.journalKey),
      value: tr(level.label),
      trailing: '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}%',
      fraction: (value / 100).clamp(-1.0, 1.0),
      color: color,
    );
  }
}

/// A panel whose rows can be tapped: a [Material], so that they show their
/// ink.
class _MaterialPanel extends StatelessWidget {
  const _MaterialPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Material(
      color: EdnaTheme.panelBg.withValues(alpha: 0.72),
      shape: EdnaTheme.panelShape(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _EngineersPanel extends StatelessWidget {
  const _EngineersPanel({required this.commander});

  final Commander commander;

  static String _stage(final EngineerStanding engineer) =>
      switch (engineer.stage) {
        EngineerStage.unlocked when engineer.rank != null => tr(
          'Unlocked, grade {grade}',
          {'grade': engineer.rank},
        ),
        final stage => tr(stage.journalName),
      };

  @override
  Widget build(final BuildContext context) {
    final engineers = [...commander.engineers]
      ..sort((a, b) {
        final byStage = b.stage.index.compareTo(a.stage.index);
        return byStage != 0 ? byStage : a.name.compareTo(b.name);
      });
    return _MaterialPanel(
      key: const ValueKey('engineers'),
      children: [
        EdnaTheme.buildHeader(tr('Engineers'), Icons.build),
        ExpansionTile(
          key: const PageStorageKey('engineers-list'),
          dense: true,
          title: Text(
            tr('{unlocked} unlocked, {invited} invited, {known} known', {
              'unlocked': commander.unlockedEngineers,
              'invited': commander.invitedEngineers,
              'known': commander.engineers.length,
            }),
            style: const TextStyle(color: EdnaTheme.textHighEmphasis),
          ),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: [
            for (final engineer in engineers)
              ListTile(
                key: ValueKey('engineer-${engineer.name}'),
                dense: true,
                title: Text(engineer.name),
                subtitle: Text(_stage(engineer)),
                trailing:
                    engineer.stage == EngineerStage.unlocked &&
                        engineer.rank != null &&
                        engineer.rank! < 5 &&
                        engineer.rankProgress != null
                    ? Text('${engineer.rankProgress}%')
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _PassengersPanel extends StatelessWidget {
  const _PassengersPanel({required this.statistics});

  final Map<String, dynamic> statistics;

  @override
  Widget build(final BuildContext context) {
    final values = statistics['Passengers'];
    if (values is! Map) return const SizedBox.shrink();
    final pattern = RegExp(
      r'^Passengers_Missions_(.+)_(vip|bulk)_(delivered|ejected)$',
      caseSensitive: false,
    );
    final kinds = <String, List<int>>{};
    for (final e in values.entries) {
      final match = pattern.firstMatch('${e.key}');
      if (match == null || e.value is! num) continue;
      final counts = kinds.putIfAbsent(
        match.group(1)!.replaceAll(' ', ''),
        () => [0, 0, 0, 0],
      );
      final vip = match.group(2)!.toLowerCase() == 'vip';
      final delivered = match.group(3)!.toLowerCase() == 'delivered';
      counts[(vip ? 0 : 2) + (delivered ? 0 : 1)] += (e.value as num).toInt();
    }
    kinds.removeWhere((_, c) => c.every((n) => n == 0));
    if (kinds.isEmpty) return const SizedBox.shrink();
    return _MaterialPanel(
      children: [
        EdnaTheme.buildHeader(
          tr('Passengers'),
          Icons.airline_seat_recline_normal,
        ),
        for (final entry in kinds.entries)
          ListTile(
            key: ValueKey('passengers-${entry.key}'),
            dense: true,
            title: Text(entry.key),
            subtitle: Text(
              tr(
                'VIP {vipDelivered} delivered, '
                '{vipEjected} lost · '
                'Bulk {bulkDelivered} delivered, '
                '{bulkEjected} lost',
                {
                  'vipDelivered': entry.value[0],
                  'vipEjected': entry.value[1],
                  'bulkDelivered': entry.value[2],
                  'bulkEjected': entry.value[3],
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// The journal's statistics, one expandable section per category.
class _StatisticsPanel extends StatelessWidget {
  const _StatisticsPanel({required this.statistics});

  final Map<String, dynamic>? statistics;

  @override
  Widget build(final BuildContext context) {
    final stats = statistics;
    final categories = <String>[
      if (stats != null) ...[
        for (final key in statisticCategories.keys)
          if (stats[key] is Map) key,
        // Categories newer than E.D.N.A.
        for (final e in stats.entries)
          if (e.value is Map && !statisticCategories.containsKey(e.key)) e.key,
      ],
    ];
    return _MaterialPanel(
      children: [
        EdnaTheme.buildHeader(tr('Flight Statistics'), Icons.bar_chart),
        if (stats == null)
          _Empty(tr('NO STATISTICS DATA RECEIVED YET.'))
        else
          for (final category in categories)
            ExpansionTile(
              key: PageStorageKey('stats-$category'),
              dense: true,
              title: Text(
                statisticCategoryTitle(category),
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              children: [
                for (final s in statisticsOf(stats[category] as Map))
                  _FactRow(
                    key: ValueKey('stat-$category-${s.key}'),
                    label: s.label,
                    value: s.value,
                  ),
              ],
            ),
      ],
    );
  }
}
