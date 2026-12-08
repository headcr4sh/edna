import 'package:material_ui/material_ui.dart';
import 'package:edna/commander/commander.dart';
import 'package:edna/commander/statistics.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/l10n/tr.dart';

/// The pilot dossier: who the commander is, their ranks, standing,
/// allegiances, engineers and statistics.
class PilotInformationPage extends StatelessWidget {
  const PilotInformationPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      appBar: AppBar(title: Text(tr('PILOT DOSSIER')), centerTitle: true),
      body: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (session.isLoading) {
            return EliteSpinner(
              message: tr('SYNCHRONIZING PILOT JOURNAL STREAM...'),
            );
          }
          return PilotDossierView(
            commander: session.cmdr ?? _fromRecords(session),
            statistics: session.statistics?.rawJson,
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

/// The dossier of [commander], with the journal's [statistics] (the document
/// of the `Statistics` event).
class PilotDossierView extends StatelessWidget {
  const PilotDossierView({super.key, this.commander, this.statistics});

  final Commander? commander;
  final Map<String, dynamic>? statistics;

  static const _skillRanks = [
    RankKind.combat,
    RankKind.trade,
    RankKind.exploration,
    RankKind.mercenary,
    RankKind.exobiologist,
    RankKind.cqc,
  ];

  static String _rankTitle(final RankKind kind) => switch (kind) {
    RankKind.combat => tr('Combat'),
    RankKind.trade => tr('Trade'),
    RankKind.exploration => tr('Exploration'),
    RankKind.mercenary => tr('Mercenary'),
    RankKind.exobiologist => tr('Exobiologist'),
    RankKind.cqc => tr('CQC / Arena'),
    RankKind.federation => tr('Federation Navy'),
    RankKind.empire => tr('Empire Navy'),
  };

  static IconData _rankIcon(final RankKind kind) => switch (kind) {
    RankKind.combat => Icons.shield,
    RankKind.trade => Icons.swap_horiz,
    RankKind.exploration => Icons.explore,
    RankKind.mercenary => Icons.directions_run,
    RankKind.exobiologist => Icons.biotech,
    RankKind.cqc => Icons.sports_esports,
    RankKind.federation => Icons.account_balance,
    RankKind.empire => Icons.castle,
  };

  @override
  Widget build(final BuildContext context) {
    final cmdr = commander ?? const Commander();
    final stats = statistics;
    final ranks = cmdr.ranks;
    int rankOf(final RankKind kind) => ranks[kind]?.rank ?? 0;

    final combatStats = stats?['Combat'];
    final explorationStats = stats?['Exploration'];
    final bounties =
        combatStats is Map && combatStats['Bounties_Claimed'] is num
        ? (combatStats['Bounties_Claimed'] as num).toInt()
        : 0;
    final systemsVisited =
        explorationStats is Map && explorationStats['Systems_Visited'] is num
        ? (explorationStats['Systems_Visited'] as num).toInt()
        : 0;

    final isEliteCombat = rankOf(RankKind.combat) >= 8;
    final isEliteTrade = rankOf(RankKind.trade) >= 8;
    final isEliteExplore = rankOf(RankKind.exploration) >= 8;

    final skill = [for (final kind in _skillRanks) ?ranks[kind]];
    final naval = [
      for (final kind in const [RankKind.federation, RankKind.empire])
        ?ranks[kind],
    ];

    return ListView(
      key: const PageStorageKey('pilot'),
      padding: const EdgeInsets.all(16.0),
      children: [
        _Header(commander: cmdr),

        // Achievements
        EdnaTheme.buildPanel(
          children: [
            EdnaTheme.buildHeader(
              tr('Achievements & Medals'),
              Icons.emoji_events,
            ),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: SizedBox(
                height: 90,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _AchievementBadge(
                      title: tr('Triple Elite'),
                      subtitle: tr('Elite in 3 fields'),
                      icon: Icons.workspace_premium,
                      isUnlocked:
                          isEliteCombat && isEliteTrade && isEliteExplore,
                    ),
                    _AchievementBadge(
                      title: tr('Combat Elite'),
                      subtitle: tr(
                        RankKind.combat.names[rankOf(
                          RankKind.combat,
                        ).clamp(0, RankKind.combat.maxRank)],
                      ),
                      icon: Icons.shield,
                      isUnlocked: isEliteCombat,
                    ),
                    _AchievementBadge(
                      title: tr('Trade Elite'),
                      subtitle: tr(
                        RankKind.trade.names[rankOf(
                          RankKind.trade,
                        ).clamp(0, RankKind.trade.maxRank)],
                      ),
                      icon: Icons.storefront,
                      isUnlocked: isEliteTrade,
                    ),
                    _AchievementBadge(
                      title: tr('Explore Elite'),
                      subtitle: tr(
                        RankKind.exploration.names[rankOf(
                          RankKind.exploration,
                        ).clamp(0, RankKind.exploration.maxRank)],
                      ),
                      icon: Icons.explore,
                      isUnlocked: isEliteExplore,
                    ),
                    _AchievementBadge(
                      title: tr('Pathfinder'),
                      subtitle: tr('Deep Space'),
                      icon: Icons.public,
                      isUnlocked:
                          rankOf(RankKind.exploration) >= 3 ||
                          systemsVisited > 50,
                    ),
                    _AchievementBadge(
                      title: tr('Bounty Hunter'),
                      subtitle: tr('Combat Ready'),
                      icon: Icons.gps_fixed,
                      isUnlocked: bounties > 0,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // Skill ranks
        EdnaTheme.buildPanel(
          children: [
            EdnaTheme.buildHeader(tr('Pilot Ranks'), Icons.military_tech),
            if (skill.isEmpty)
              _Empty(tr('NO RANK DATA RECEIVED YET.'))
            else
              ..._divided([
                for (final rank in skill)
                  _RankRow(
                    key: ValueKey('rank-${rank.kind.name}'),
                    title: _rankTitle(rank.kind),
                    rank: rank,
                    icon: _rankIcon(rank.kind),
                  ),
              ]),
          ],
        ),

        // Naval ranks
        EdnaTheme.buildPanel(
          children: [
            EdnaTheme.buildHeader(tr('Naval Ranks'), Icons.flag),
            if (naval.isEmpty)
              _Empty(tr('NO NAVAL DATA RECEIVED YET.'))
            else
              ..._divided([
                for (final rank in naval)
                  _RankRow(
                    key: ValueKey('rank-${rank.kind.name}'),
                    title: _rankTitle(rank.kind),
                    rank: rank,
                    icon: _rankIcon(rank.kind),
                  ),
              ]),
          ],
        ),

        // Superpower reputation
        if (cmdr.reputation.isNotEmpty)
          EdnaTheme.buildPanel(
            children: [
              EdnaTheme.buildHeader(tr('Superpower Reputation'), Icons.public),
              ..._divided([
                for (final e in cmdr.reputation.entries)
                  _ReputationRow(
                    key: ValueKey('reputation-${e.key.name}'),
                    power: e.key,
                    value: e.value,
                  ),
              ]),
            ],
          ),

        if (cmdr.powerplay case final pledge?)
          EdnaTheme.buildPanel(
            children: [
              EdnaTheme.buildHeader(tr('Powerplay'), Icons.bolt),
              _Facts(
                key: const ValueKey('powerplay'),
                facts: [
                  (tr('Power'), pledge.power),
                  if (pledge.rank != null)
                    (tr('Rank'), formatNumber(pledge.rank!)),
                  if (pledge.merits != null)
                    (tr('Merits'), formatNumber(pledge.merits!)),
                  if (pledge.timePledged != null)
                    (tr('Time pledged'), formatDuration(pledge.timePledged!)),
                ],
              ),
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

        if (cmdr.engineers.isNotEmpty) _EngineersPanel(commander: cmdr),

        if (stats != null) _PassengersPanel(statistics: stats),

        _StatisticsPanel(statistics: stats),
      ],
    );
  }
}

/// [widgets] with dividers between them.
List<Widget> _divided(final List<Widget> widgets) => [
  for (var i = 0; i < widgets.length; i++) ...[
    if (i > 0) const Divider(color: Colors.white12, height: 1),
    widgets[i],
  ],
];

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.all(16.0),
    child: Text(
      text,
      style: const TextStyle(color: EdnaTheme.textDisabled, fontSize: 12),
    ),
  );
}

/// The name of the commander with credits, ship and game mode.
class _Header extends StatelessWidget {
  const _Header({required this.commander});

  final Commander commander;

  String? get _ship {
    final ship = commander.ship;
    if (ship == null) return null;
    return [
      tr(ship.displayType),
      if (ship.name != null) '"${ship.name}"',
      if (ship.ident != null) ship.ident!,
    ].join(' ');
  }

  String? get _mode => switch (commander.gameMode) {
    null => null,
    'Open' => tr('Open play'),
    'Solo' => tr('Solo'),
    'Group' when commander.group != null => tr('Private group {group}', {
      'group': commander.group,
    }),
    'Group' => tr('Private group'),
    final other => other,
  };

  @override
  Widget build(final BuildContext context) {
    final name = commander.name ?? tr('CMDR UNKNOWN');
    final combat = commander.ranks[RankKind.combat];
    final ship = _ship;
    final mode = _mode;
    final fuel = commander.ship?.fuelLevel;
    final tank = commander.ship?.fuelCapacity;
    final facts = <(String, String, Key)>[
      if (commander.credits != null)
        (
          tr('Credits'),
          formatCredits(commander.credits!),
          const ValueKey('cmdr-credits'),
        ),
      if (commander.loan != null && commander.loan! > 0)
        (
          tr('Loan'),
          formatCredits(commander.loan!),
          const ValueKey('cmdr-loan'),
        ),
      if (commander.wealth != null)
        (
          tr('Current Wealth'),
          formatCredits(commander.wealth!),
          const ValueKey('cmdr-wealth'),
        ),
      if (ship != null) (tr('Ship'), ship, const ValueKey('cmdr-ship')),
      if (fuel != null && tank != null && tank > 0)
        (
          tr('Fuel'),
          tr('{level} of {capacity} t', {
            'level': fuel.toStringAsFixed(1),
            'capacity': tank.toStringAsFixed(0),
          }),
          const ValueKey('cmdr-fuel'),
        ),
      if (mode != null) (tr('Game mode'), mode, const ValueKey('cmdr-mode')),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: EdnaTheme.orange, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: EdnaTheme.orange.withValues(alpha: 0.2),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: EdnaTheme.orange, width: 2),
                  color: Colors.black,
                ),
                child: Icon(Icons.person, color: EdnaTheme.orange, size: 36),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('COMMANDER'),
                      style: TextStyle(
                        color: EdnaTheme.darkOrange,
                        fontSize: 11,
                        letterSpacing: 2.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name.toUpperCase(),
                      key: const ValueKey('cmdr-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: EdnaTheme.orange,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                    if (combat != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        tr('STATUS: ACTIVE • COMBAT: {rank}', {
                          'rank': tr(combat.name).toUpperCase(),
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EdnaTheme.textMediumEmphasis,
                          fontSize: 10,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final (label, value, key) in facts)
              _FactRow(key: key, label: label, value: value),
          ],
        ],
      ),
    );
  }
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

class _RankRow extends StatelessWidget {
  const _RankRow({
    super.key,
    required this.title,
    required this.rank,
    required this.icon,
  });

  final String title;
  final CommanderRank rank;
  final IconData icon;

  @override
  Widget build(final BuildContext context) {
    final maxed = rank.rank >= rank.kind.maxRank;
    final progress = maxed ? 100 : (rank.progress ?? 0).clamp(0, 100);
    return _BarRow(
      icon: icon,
      title: title,
      value: tr(rank.name),
      trailing: maxed ? tr('MAX') : '$progress%',
      fraction: progress / 100.0,
    );
  }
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
    return _BarRow(
      icon: switch (power) {
        Superpower.federation => Icons.account_balance,
        Superpower.empire => Icons.castle,
        Superpower.alliance => Icons.handshake,
        Superpower.independent => Icons.flag_outlined,
      },
      title: tr(power.journalKey),
      value: tr(level.label),
      trailing: '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}',
      fraction: ((value + 100) / 200).clamp(0.0, 1.0),
      color: color,
    );
  }
}

/// A row with an icon, a title, a value and a bar below.
class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.trailing,
    required this.fraction,
    this.color,
  });

  final IconData icon;
  final String title;
  final String value;
  final String trailing;
  final double fraction;
  final Color? color;

  @override
  Widget build(final BuildContext context) {
    final color = this.color ?? EdnaTheme.orange;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: EdnaTheme.orange.withValues(alpha: 0.1),
              border: Border.all(color: EdnaTheme.darkOrange, width: 1),
            ),
            child: Icon(icon, color: EdnaTheme.orange, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EdnaTheme.textMediumEmphasis,
                          fontSize: 12,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    Text(
                      trailing,
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: fraction,
                    backgroundColor: Colors.black45,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                    minHeight: 4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementBadge extends StatelessWidget {
  const _AchievementBadge({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isUnlocked,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool isUnlocked;

  @override
  Widget build(final BuildContext context) {
    final color = isUnlocked ? EdnaTheme.orange : Colors.white24;
    return Container(
      width: 100,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isUnlocked
            ? EdnaTheme.orange.withValues(alpha: 0.08)
            : Colors.black26,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: isUnlocked ? EdnaTheme.darkOrange : Colors.white10,
          width: 1,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isUnlocked
                  ? EdnaTheme.textHighEmphasis
                  : EdnaTheme.textDisabled,
              fontSize: 9,
            ),
          ),
        ],
      ),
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
    return EdnaTheme.buildPanel(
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
