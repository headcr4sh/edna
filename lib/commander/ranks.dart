/// The ranks of a commander, as EDDI names them (`CombatRating`,
/// `TradeRating`, `ExplorationRating`, `MercenaryRating`,
/// `ExobiologistRating`, `CQCRating`, `FederationRating`, `EmpireRating`).
///
/// [journalKey] is the name of the rank in the journal's `Rank`, `Progress`
/// and `Promotion` events.
enum RankKind {
  combat('Combat', [
    'Harmless',
    'Mostly Harmless',
    'Novice',
    'Competent',
    'Expert',
    'Master',
    'Dangerous',
    'Deadly',
    ..._eliteRanks,
  ]),
  trade('Trade', [
    'Penniless',
    'Mostly Penniless',
    'Peddler',
    'Dealer',
    'Merchant',
    'Broker',
    'Entrepreneur',
    'Tycoon',
    ..._eliteRanks,
  ]),
  exploration('Explore', [
    'Aimless',
    'Mostly Aimless',
    'Scout',
    'Surveyor',
    'Trailblazer',
    'Pathfinder',
    'Ranger',
    'Pioneer',
    ..._eliteRanks,
  ]),
  // On foot combat: the journal calls it "Soldier", EDDI "Mercenary".
  mercenary('Soldier', [
    'Defenceless',
    'Mostly Defenceless',
    'Rookie',
    'Soldier',
    'Gunslinger',
    'Warrior',
    'Gladiator',
    'Deadeye',
    ..._eliteRanks,
  ]),
  exobiologist('Exobiologist', [
    'Directionless',
    'Mostly Directionless',
    'Compiler',
    'Collector',
    'Cataloguer',
    'Taxonomist',
    'Ecologist',
    'Geneticist',
    ..._eliteRanks,
  ]),
  cqc('CQC', [
    'Helpless',
    'Mostly Helpless',
    'Amateur',
    'Semi-professional',
    'Professional',
    'Champion',
    'Hero',
    'Legend',
    ..._eliteRanks,
  ]),
  federation('Federation', [
    'None',
    'Recruit',
    'Cadet',
    'Midshipman',
    'Petty Officer',
    'Chief Petty Officer',
    'Warrant Officer',
    'Ensign',
    'Lieutenant',
    'Lieutenant Commander',
    'Post Commander',
    'Post Captain',
    'Rear Admiral',
    'Vice Admiral',
    'Admiral',
  ]),
  empire('Empire', [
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
  ]);

  const RankKind(this.journalKey, this.names);

  final String journalKey;

  /// The English names of the ranks, lowest first.
  final List<String> names;

  /// The highest rank there is.
  int get maxRank => names.length - 1;

  /// Whether the rank is one of a navy rather than a skill.
  bool get naval => this == federation || this == empire;

  /// The English name of [rank], `null` if there is no such rank.
  String? nameOf(final int rank) =>
      rank >= 0 && rank < names.length ? names[rank] : null;

  static RankKind? fromJournalKey(final String key) {
    for (final kind in values) {
      if (kind.journalKey == key) return kind;
    }
    return null;
  }
}

/// The skill ranks end in Elite and five Elite ranks beyond it (Odyssey).
const _eliteRanks = [
  'Elite',
  'Elite I',
  'Elite II',
  'Elite III',
  'Elite IV',
  'Elite V',
];

/// How a superpower thinks of the commander, as EDDI's reputation thresholds
/// put it (the journal's `Reputation` runs from -100 to +100).
enum ReputationLevel {
  hostile('Hostile'),
  unfriendly('Unfriendly'),
  neutral('Neutral'),
  cordial('Cordial'),
  friendly('Friendly'),
  allied('Allied');

  const ReputationLevel(this.label);

  final String label;

  static ReputationLevel of(final double reputation) {
    if (reputation < -90) return hostile;
    if (reputation < -35) return unfriendly;
    if (reputation < 4) return neutral;
    if (reputation < 35) return cordial;
    if (reputation < 90) return friendly;
    return allied;
  }
}

/// The superpowers the journal's `Reputation` event tells about.
enum Superpower {
  federation('Federation'),
  empire('Empire'),
  alliance('Alliance'),
  independent('Independent');

  const Superpower(this.journalKey);

  /// The key in the `Reputation` event, which is also the English name.
  final String journalKey;
}

/// How far the commander came with an engineer, see `EngineerProgress`.
enum EngineerStage {
  known('Known'),
  invited('Invited'),
  acquainted('Acquainted'),
  unlocked('Unlocked'),
  barred('Barred');

  const EngineerStage(this.journalName);

  final String journalName;

  static EngineerStage? fromJournal(final Object? name) {
    for (final stage in values) {
      if (stage.journalName == name) return stage;
    }
    return null;
  }
}
