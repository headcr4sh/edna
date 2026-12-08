import 'package:flutter/material.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/l10n/tr.dart';

class PilotInformationPage extends StatefulWidget {
  const PilotInformationPage({super.key});

  @override
  State<PilotInformationPage> createState() => _PilotInformationPageState();
}

class _PilotInformationPageState extends State<PilotInformationPage> {
  final _sessionStorage = SessionStorage();

  // Elite Dangerous rank names mapping
  static String _getCombatRankName(int rank) {
    const ranks = [
      'Harmless',
      'Mostly Harmless',
      'Novice',
      'Competent',
      'Expert',
      'Master',
      'Dangerous',
      'Deadly',
      'Elite',
      'Elite I',
      'Elite II',
      'Elite III',
      'Elite IV',
      'Elite V',
    ];
    if (rank >= 0 && rank < ranks.length) return tr(ranks[rank]);
    return tr('Rank {rank}', {'rank': rank});
  }

  static String _getTradeRankName(int rank) {
    const ranks = [
      'Penniless',
      'Mostly Penniless',
      'Peddler',
      'Dealer',
      'Merchant',
      'Broker',
      'Entrepreneur',
      'Tycoon',
      'Elite',
      'Elite I',
      'Elite II',
      'Elite III',
      'Elite IV',
      'Elite V',
    ];
    if (rank >= 0 && rank < ranks.length) return tr(ranks[rank]);
    return tr('Rank {rank}', {'rank': rank});
  }

  static String _getExploreRankName(int rank) {
    const ranks = [
      'Aimless',
      'Mostly Aimless',
      'Scout',
      'Surveyor',
      'Trailblazer',
      'Pathfinder',
      'Ranger',
      'Pioneer',
      'Elite',
      'Elite I',
      'Elite II',
      'Elite III',
      'Elite IV',
      'Elite V',
    ];
    if (rank >= 0 && rank < ranks.length) return tr(ranks[rank]);
    return tr('Rank {rank}', {'rank': rank});
  }

  static String _getEmpireRankName(int rank) {
    const ranks = [
      'None',
      'Outsider',
      'Serf',
      'Master',
      'Squire',
      'Knight',
      'Lord',
      'Baron',
      'Viscount',
      'Count',
      'Earl',
      'Marquis',
      'Duke',
      'Prince',
      'King',
    ];
    if (rank >= 0 && rank < ranks.length) return tr(ranks[rank]);
    return tr('Rank {rank}', {'rank': rank});
  }

  static String _getFederationRankName(int rank) {
    const ranks = [
      'None',
      'Recruit',
      'Cadet',
      'Midshipman',
      'Petty Officer',
      'Chief Petty Officer',
      'Warrant Officer',
      'Ensign',
      'Lieutenant',
      'Lt Commander',
      'Post Commander',
      'Post Captain',
      'Rear Admiral',
      'Vice Admiral',
      'Admiral',
    ];
    if (rank >= 0 && rank < ranks.length) return tr(ranks[rank]);
    return tr('Rank {rank}', {'rank': rank});
  }

  static String _getCQCRankName(int rank) {
    const ranks = [
      'Helpless',
      'Mostly Helpless',
      'Amateur',
      'Semi-Professional',
      'Professional',
      'Champion',
      'Hero',
      'Gladiator',
      'Elite',
      'Elite I',
      'Elite II',
      'Elite III',
      'Elite IV',
      'Elite V',
    ];
    if (rank >= 0 && rank < ranks.length) return tr(ranks[rank]);
    return tr('Rank {rank}', {'rank': rank});
  }

  Widget _buildRankRow({
    required String title,
    required String rankName,
    required int progressPercent,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: EdnaTheme.orange.withOpacity(0.1),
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      '$progressPercent%',
                      style: TextStyle(
                        color: EdnaTheme.orange,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  rankName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: EdnaTheme.orange,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: progressPercent / 100.0,
                    backgroundColor: Colors.black45,
                    valueColor: AlwaysStoppedAnimation<Color>(EdnaTheme.orange),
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

  Widget _buildAchievementBadge({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isUnlocked,
  }) {
    final color = isUnlocked ? EdnaTheme.orange : Colors.white24;
    return Container(
      width: 100,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isUnlocked ? EdnaTheme.orange.withOpacity(0.08) : Colors.black26,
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

  @override
  Widget build(final BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('PILOT DOSSIER')), centerTitle: true),
      body: ListenableBuilder(
        listenable: _sessionStorage,
        builder: (context, _) {
          if (_sessionStorage.isLoading) {
            return EliteSpinner(
              message: tr('SYNCHRONIZING PILOT JOURNAL STREAM...'),
            );
          }

          final commanderName =
              _sessionStorage.commander?.name ?? tr('CMDR UNKNOWN');
          final rank = _sessionStorage.rank;
          final progress = _sessionStorage.progress;
          final stats = _sessionStorage.statistics;

          // Combat stats
          final combatBounties =
              (stats?.combat?['Bounties_Claimed'] as num?)?.toInt() ?? 0;
          final totalProfit =
              (stats?.bankAccount?['Current_Wealth'] as num?)?.toInt() ?? 0;
          final systemsVisited =
              (stats?.exploration?['Systems_Visited'] as num?)?.toInt() ?? 0;

          final passengers = {
            for (final e in (stats?.passengersByKind ?? const {}).entries)
              if (e.value.delivered + e.value.ejected > 0) e.key: e.value,
          };

          // Achievements unlocked logic based on progress / stats
          final isEliteCombat = (rank?.combat ?? 0) >= 8;
          final isEliteTrade = (rank?.trade ?? 0) >= 8;
          final isEliteExplore = (rank?.explore ?? 0) >= 8;
          final isTripleElite = isEliteCombat && isEliteTrade && isEliteExplore;
          final isExplorer = (rank?.explore ?? 0) >= 3 || systemsVisited > 50;
          final isBountyHunter = combatBounties > 0;

          return ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              // Pilot Header Box
              Container(
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: EdnaTheme.panelBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: EdnaTheme.orange, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: EdnaTheme.orange.withOpacity(0.2),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: EdnaTheme.orange, width: 2),
                        color: Colors.black,
                      ),
                      child: Icon(
                        Icons.person,
                        color: EdnaTheme.orange,
                        size: 36,
                      ),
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
                            commanderName.toUpperCase(),
                            style: TextStyle(
                              color: EdnaTheme.orange,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                          if (rank != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              tr('STATUS: ACTIVE • COMBAT: {rank}', {
                                'rank': _getCombatRankName(
                                  rank.combat,
                                ).toUpperCase(),
                              }),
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
              ),

              // Achievements Section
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
                          _buildAchievementBadge(
                            title: tr('Triple Elite'),
                            subtitle: tr('Elite in 3 fields'),
                            icon: Icons.workspace_premium,
                            isUnlocked: isTripleElite,
                          ),
                          _buildAchievementBadge(
                            title: tr('Combat Elite'),
                            subtitle: _getCombatRankName(rank?.combat ?? 0),
                            icon: Icons.shield,
                            isUnlocked: isEliteCombat,
                          ),
                          _buildAchievementBadge(
                            title: tr('Trade Elite'),
                            subtitle: _getTradeRankName(rank?.trade ?? 0),
                            icon: Icons.storefront,
                            isUnlocked: isEliteTrade,
                          ),
                          _buildAchievementBadge(
                            title: tr('Explore Elite'),
                            subtitle: _getExploreRankName(rank?.explore ?? 0),
                            icon: Icons.explore,
                            isUnlocked: isEliteExplore,
                          ),
                          _buildAchievementBadge(
                            title: tr('Pathfinder'),
                            subtitle: tr('Deep Space'),
                            icon: Icons.public,
                            isUnlocked: isExplorer,
                          ),
                          _buildAchievementBadge(
                            title: tr('Bounty Hunter'),
                            subtitle: tr('Combat Ready'),
                            icon: Icons.gps_fixed,
                            isUnlocked: isBountyHunter,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Passenger missions, by kind of passenger
              if (passengers.isNotEmpty)
                EdnaTheme.buildPanel(
                  children: [
                    EdnaTheme.buildHeader(
                      tr('Passengers'),
                      Icons.airline_seat_recline_normal,
                    ),
                    for (final entry in passengers.entries)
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
                              'vipDelivered': entry.value.vipDelivered,
                              'vipEjected': entry.value.vipEjected,
                              'bulkDelivered': entry.value.bulkDelivered,
                              'bulkEjected': entry.value.bulkEjected,
                            },
                          ),
                        ),
                      ),
                  ],
                ),

              // Combat, Trade & Exploration Ranks
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(tr('Pilot Ranks'), Icons.military_tech),
                  if (rank == null)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        tr('NO RANK DATA RECEIVED YET.'),
                        style: TextStyle(
                          color: EdnaTheme.textDisabled,
                          fontSize: 12,
                        ),
                      ),
                    )
                  else ...[
                    _buildRankRow(
                      title: tr('Combat'),
                      rankName: _getCombatRankName(rank.combat),
                      progressPercent: progress?.combat ?? 0,
                      icon: Icons.shield,
                    ),
                    const Divider(color: Colors.white12, height: 1),
                    _buildRankRow(
                      title: tr('Trade'),
                      rankName: _getTradeRankName(rank.trade),
                      progressPercent: progress?.trade ?? 0,
                      icon: Icons.swap_horiz,
                    ),
                    const Divider(color: Colors.white12, height: 1),
                    _buildRankRow(
                      title: tr('Exploration'),
                      rankName: _getExploreRankName(rank.explore),
                      progressPercent: progress?.explore ?? 0,
                      icon: Icons.explore,
                    ),
                    const Divider(color: Colors.white12, height: 1),
                    _buildRankRow(
                      title: tr('CQC / Arena'),
                      rankName: _getCQCRankName(rank.cqc),
                      progressPercent: progress?.cqc ?? 0,
                      icon: Icons.sports_esports,
                    ),
                  ],
                ],
              ),

              // Galactic Federation & Empire Naval Ranks
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(tr('Naval Ranks'), Icons.flag),
                  if (rank == null)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        tr('NO NAVAL DATA RECEIVED YET.'),
                        style: TextStyle(
                          color: EdnaTheme.textDisabled,
                          fontSize: 12,
                        ),
                      ),
                    )
                  else ...[
                    _buildRankRow(
                      title: tr('Federation Navy'),
                      rankName: _getFederationRankName(rank.federation),
                      progressPercent: progress?.federation ?? 0,
                      icon: Icons.account_balance,
                    ),
                    const Divider(color: Colors.white12, height: 1),
                    _buildRankRow(
                      title: tr('Empire Navy'),
                      rankName: _getEmpireRankName(rank.empire),
                      progressPercent: progress?.empire ?? 0,
                      icon: Icons.castle,
                    ),
                  ],
                ],
              ),

              // Statistics Summary
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(
                    tr('Flight Statistics'),
                    Icons.bar_chart,
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: stats == null
                        ? Text(
                            tr('NO STATISTICS DATA RECEIVED YET.'),
                            style: TextStyle(
                              color: EdnaTheme.textDisabled,
                              fontSize: 12,
                            ),
                          )
                        : Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    tr('Bounties Claimed'),
                                    style: TextStyle(
                                      color: EdnaTheme.textHighEmphasis,
                                    ),
                                  ),
                                  Text(
                                    '$combatBounties',
                                    style: TextStyle(
                                      color: EdnaTheme.orange,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    tr('Systems Visited'),
                                    style: TextStyle(
                                      color: EdnaTheme.textHighEmphasis,
                                    ),
                                  ),
                                  Text(
                                    '$systemsVisited',
                                    style: TextStyle(
                                      color: EdnaTheme.orange,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    tr('Current Wealth'),
                                    style: TextStyle(
                                      color: EdnaTheme.textHighEmphasis,
                                    ),
                                  ),
                                  Text(
                                    tr('{amount} CR', {'amount': totalProfit}),
                                    style: TextStyle(
                                      color: EdnaTheme.orange,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
