import 'dart:math' as math;

import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/commander/commander.dart';
import 'package:edna/commander/statistics.dart';
import 'package:edna/crime/crime_view.dart';
import 'package:edna/earnings/earnings_view.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/widgets/inara_avatar.dart';
import 'package:material_ui/material_ui.dart';

/// The pilot dossier: who the commander is, what they earned in this session,
/// their vouchers, fines and bounties, their ranks, standing, allegiances, engineers and statistics.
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
            return EliteSpinner(message: tr('READING THE JOURNAL...'));
          }
          return PilotDossierView(
            commander: session.cmdr ?? _fromRecords(session),
            statistics: session.statistics?.rawJson,
            frontierSquadron: session.capi?.squadron,
            earnings: EarningsView(
              earnings: session.earnings,
              unsoldExploration: session.exploration.unsoldScans,
              rebuy: session.ship?.rebuy,
              ended: !session.isGameRunning,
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

  static const _shownRanks = [
    RankKind.combat,
    RankKind.trade,
    RankKind.exploration,
    RankKind.mercenary,
    RankKind.exobiologist,
    RankKind.cqc,
    RankKind.federation,
    RankKind.empire,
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

    final shown = [for (final kind in _shownRanks) ?ranks[kind]];

    return ListView(
      key: const PageStorageKey('pilot'),
      padding: const EdgeInsets.all(16.0),
      children: [
        _Header(commander: cmdr, directory: directory),

        ?earnings,

        ?legal,

        // Ranks, those of the navies last
        EdnaTheme.buildPanel(
          children: [
            EdnaTheme.buildHeader(tr('Pilot Ranks'), Icons.military_tech),
            if (shown.isEmpty)
              _Empty(tr('NO RANK DATA RECEIVED YET.'))
            else
              _Gauges([
                for (final rank in shown)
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
              _Gauges([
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

/// [gauges] side by side, in as many rows as they need.
class _Gauges extends StatelessWidget {
  const _Gauges(this.gauges);

  final List<Widget> gauges;

  /// The least and the most room of a gauge.
  static const double _minWidth = 100;
  static const double _maxWidth = 140;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
    child: LayoutBuilder(
      builder: (final context, final constraints) {
        final width = constraints.maxWidth;
        final columns = math.max(1, width ~/ _minWidth);
        return Wrap(
          runSpacing: 12,
          children: [
            for (final gauge in gauges)
              SizedBox(
                width: math.min(width / columns, _maxWidth),
                child: gauge,
              ),
          ],
        );
      },
    ),
  );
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

/// The picture and the name of the commander, and to the right - below, on
/// narrow screens - the credits and the game mode.
class _Header extends StatelessWidget {
  const _Header({required this.commander, this.directory});

  final Commander commander;
  final CommanderDirectory? directory;

  /// The width of the picture of the commander.
  static const double _pictureSize = 60;

  /// From this width on everything is in one row.
  static const double _wideFrom = 560;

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
    final mode = _mode;
    final facts = [
      if (commander.credits case final credits?)
        _HeaderFact(
          key: const ValueKey('cmdr-credits'),
          label: tr('Credits'),
          value: formatCredits(credits),
        ),
      if (commander.loan case final loan? when loan > 0)
        _HeaderFact(
          key: const ValueKey('cmdr-loan'),
          label: tr('Loan'),
          value: formatCredits(loan),
        ),
      if (mode != null)
        _HeaderFact(
          key: const ValueKey('cmdr-mode'),
          label: tr('Game mode'),
          value: mode,
        ),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg,
        border: EdnaTheme.frame(color: EdnaTheme.orange),
        boxShadow: [
          BoxShadow(
            color: EdnaTheme.orange.withValues(alpha: 0.2),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (final context, final constraints) {
          final wide = constraints.maxWidth >= _wideFrom;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _picture(),
                  const SizedBox(width: 16),
                  Expanded(child: _name()),
                  if (wide && facts.isNotEmpty) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 32,
                        runSpacing: 12,
                        children: facts,
                      ),
                    ),
                  ],
                ],
              ),
              if (!wide && facts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(spacing: 32, runSpacing: 12, children: facts),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _picture() {
    final icon = Icon(Icons.person, color: EdnaTheme.orange, size: 36);
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: EdnaTheme.frame(
          color: EdnaTheme.orange,
          width: EdnaTheme.strongLine,
        ),
        color: Colors.black,
      ),
      child: SizedBox.square(
        dimension: _pictureSize,
        child: switch ((commander.name, directory)) {
          (final name?, final directory?) => InaraAvatar(
            key: const ValueKey('cmdr-avatar'),
            name: name,
            directory: directory,
            size: _pictureSize,
            borderRadius: BorderRadius.circular(_pictureSize / 2),
            fallback: icon,
          ),
          _ => icon,
        },
      ),
    );
  }

  Widget _name() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(tr('COMMANDER'), style: EdnaTheme.subHeading),
      const SizedBox(height: 4),
      Text(
        (commander.name ?? tr('CMDR UNKNOWN')).toUpperCase(),
        key: const ValueKey('cmdr-name'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: EdnaTheme.orange,
          fontSize: EdnaTheme.fontTitle,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    ],
  );
}

/// A value of the [_Header] below its label.
class _HeaderFact extends StatelessWidget {
  const _HeaderFact({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(final BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label.toUpperCase(), style: EdnaTheme.subHeading),
      const SizedBox(height: 4),
      Text(
        value,
        style: TextStyle(
          color: EdnaTheme.orange,
          fontSize: EdnaTheme.fontLarge,
          fontWeight: FontWeight.bold,
        ),
      ),
    ],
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
    return _Gauge(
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
    return _Gauge(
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

/// A circle around an icon which closes with the progress, and below it how
/// far it is, what it is about and the level reached.
class _Gauge extends StatelessWidget {
  const _Gauge({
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

  /// The progress in words, directly below the circle.
  final String trailing;

  /// How far the circle is closed, from 0 to 1; below 0 it closes the other
  /// way round.
  final double fraction;
  final Color? color;

  @override
  Widget build(final BuildContext context) {
    final color = this.color ?? EdnaTheme.orange;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        children: [
          CustomPaint(
            painter: _GaugePainter(
              fraction: fraction,
              color: color,
              track: EdnaTheme.rule,
            ),
            child: SizedBox.square(
              dimension: 56,
              child: Icon(icon, color: color, size: 24),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            trailing,
            style: EdnaTheme.numbers(
              color: color,
              fontSize: EdnaTheme.fontSmall,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: EdnaTheme.subHeading.copyWith(
              fontSize: EdnaTheme.fontTiny,
              letterSpacing: 0,
            ),
          ),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: EdnaTheme.fontSmall,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  static const double _stroke = 4;

  @override
  void paint(final Canvas canvas, final Size size) {
    final circle = (Offset.zero & size).deflate(_stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..color = track;
    canvas
      ..drawOval(circle, paint)
      ..drawArc(
        circle,
        -math.pi / 2,
        fraction * 2 * math.pi,
        false,
        paint..color = color,
      );
  }

  @override
  bool shouldRepaint(final _GaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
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
