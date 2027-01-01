import 'package:edna/player_state/state_table.dart';

/// A community goal the player joined, as the journal's `CommunityGoal`
/// event tells.
final class CommunityGoal {
  const CommunityGoal({
    required this.id,
    required this.title,
    this.system,
    this.market,
    this.expiry,
    this.complete = false,
    this.total,
    this.contribution,
    this.contributors,
    this.percentile,
    this.tier,
    this.topTier,
    this.topRankSize,
    this.inTopRank = false,
    this.bonus,
  });

  final int id;
  final String title;
  final String? system;
  final String? market;
  final DateTime? expiry;
  final bool complete;

  /// What all commanders brought so far, and the player.
  final int? total;
  final int? contribution;
  final int? contributors;

  /// The percentile band the player is in (e.g. 10 for the top 10 %).
  final int? percentile;

  /// The tier reached, and the top tier (e.g. `Tier 8`).
  final int? tier;
  final String? topTier;
  final int? topRankSize;
  final bool inTopRank;

  /// The reward of the player at the moment, in credits.
  final int? bonus;

  /// The time left at [now], `null` without expiry; never negative.
  Duration? remaining(final DateTime now) {
    if (expiry == null) return null;
    final left = expiry!.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'system': ?system,
    'market': ?market,
    if (expiry != null) 'expiry': expiry!.toUtc().toIso8601String(),
    if (complete) 'complete': true,
    'total': ?total,
    'contribution': ?contribution,
    'contributors': ?contributors,
    'percentile': ?percentile,
    'tier': ?tier,
    'topTier': ?topTier,
    'topRankSize': ?topRankSize,
    if (inTopRank) 'inTopRank': true,
    'bonus': ?bonus,
  };

  static CommunityGoal? tryFromJson(final Object? json) {
    if (json is! Map || json['id'] is! int || json['title'] is! String) {
      return null;
    }
    int? i(final String k) => json[k] is int ? json[k] as int : null;
    String? s(final String k) => json[k] is String ? json[k] as String : null;
    return CommunityGoal(
      id: json['id'] as int,
      title: json['title'] as String,
      system: s('system'),
      market: s('market'),
      expiry: DateTime.tryParse('${json['expiry']}'),
      complete: json['complete'] == true,
      total: i('total'),
      contribution: i('contribution'),
      contributors: i('contributors'),
      percentile: i('percentile'),
      tier: i('tier'),
      topTier: s('topTier'),
      topRankSize: i('topRankSize'),
      inTopRank: json['inTopRank'] == true,
      bonus: i('bonus'),
    );
  }

  static List<CommunityGoal> listFromJson(final Object? json) => [
    if (json is List)
      for (final g in json) ?CommunityGoal.tryFromJson(g),
  ];

  /// One entry of `CurrentGoals` of the journal's `CommunityGoal` event.
  static CommunityGoal? fromJournal(final Object? json) {
    if (json is! Map || json['CGID'] is! num || json['Title'] is! String) {
      return null;
    }
    int? i(final String k) => json[k] is num ? (json[k] as num).toInt() : null;
    String? s(final String k) =>
        json[k] is String && (json[k] as String).isNotEmpty
        ? json[k] as String
        : null;
    final topTier = json['TopTier'];
    return CommunityGoal(
      id: (json['CGID'] as num).toInt(),
      title: json['Title'] as String,
      system: s('SystemName'),
      market: s('MarketName'),
      expiry: DateTime.tryParse('${json['Expiry']}')?.toUtc(),
      complete: json['IsComplete'] == true,
      total: i('CurrentTotal'),
      contribution: i('PlayerContribution'),
      contributors: i('NumContributors'),
      percentile: i('PlayerPercentileBand'),
      tier: tierNumber(json['TierReached']),
      topTier: topTier is Map && topTier['Name'] is String
          ? topTier['Name'] as String
          : null,
      topRankSize: i('TopRankSize'),
      inTopRank: json['PlayerInTopRank'] == true,
      bonus: i('Bonus'),
    );
  }
}

/// The number of a tier such as `Tier 3`, `null` for anything else.
int? tierNumber(final Object? tier) {
  if (tier is num) return tier.toInt();
  if (tier is! String) return null;
  final match = RegExp(r'(\d+)').firstMatch(tier);
  return match == null ? null : int.parse(match.group(1)!);
}

/// Folds the journal into the community goals the player joined:
/// `CommunityGoal` tells all of them at once, `CommunityGoalReward` and
/// `CommunityGoalDiscard` end one.
class CommunityGoalTracker {
  static const tables = [
    StateTable('commander_goal', {
      'id': 'goal_id INTEGER',
      'title': 'title TEXT',
      'system': 'system TEXT',
      'market': 'market TEXT',
      'expiry': 'expiry TEXT',
      'complete': 'complete BOOLEAN',
      'total': 'total INTEGER',
      'contribution': 'contribution INTEGER',
      'contributors': 'contributors INTEGER',
      'percentile': 'percentile INTEGER',
      'tier': 'tier INTEGER',
      'topTier': 'top_tier TEXT',
      'topRankSize': 'top_rank_size INTEGER',
      'inTopRank': 'in_top_rank BOOLEAN',
      'bonus': 'bonus INTEGER',
    }, index: 'position'),
  ];

  static const events = {
    'CommunityGoal',
    'CommunityGoalReward',
    'CommunityGoalDiscard',
  };

  /// For how long a goal which ended is still shown: its reward may be waiting.
  static const _ended = Duration(days: 30);

  List<Object?> toJson() => [for (final g in _goals) g.toJson()];

  void restore(final Object? json) =>
      _goals = List.unmodifiable(CommunityGoal.listFromJson(json));

  /// The [goals] to show at [now]: the game does not tell of the end of one
  /// whose reward was never collected.
  List<CommunityGoal> goalsAt(final DateTime now) => [
    for (final g in _goals)
      if (g.expiry?.add(_ended).isAfter(now) ?? true) g,
  ];

  List<CommunityGoal> _goals = const [];
  List<CommunityGoal> get goals => _goals;

  void clear() => _goals = const [];

  /// Takes the journal event [json] into account; returns whether the goals
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    switch (json['event']) {
      case 'CommunityGoal':
        final current = json['CurrentGoals'];
        if (current is! List) return false;
        _goals = List.unmodifiable([
          for (final g in current) ?CommunityGoal.fromJournal(g),
        ]);
        return true;
      case 'CommunityGoalReward' || 'CommunityGoalDiscard':
        final id = json['CGID'];
        if (id is! num) return false;
        final before = _goals.length;
        _goals = List.unmodifiable(_goals.where((g) => g.id != id.toInt()));
        return _goals.length != before;
    }
    return false;
  }
}
