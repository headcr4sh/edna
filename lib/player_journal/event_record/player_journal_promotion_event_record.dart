import 'package:edna/player_journal/player_journal.dart';

/// A rank went up. Only the field of that rank is set.
class PlayerJournalPromotionEventRecord extends PlayerJournalEventRecord {
  static const type = 'Promotion';

  final int? _combat;
  int? get combat => _combat;

  final int? _trade;
  int? get trade => _trade;

  final int? _explore;
  int? get explore => _explore;

  final int? _soldier;
  int? get soldier => _soldier;

  final int? _exobiologist;
  int? get exobiologist => _exobiologist;

  final int? _empire;
  int? get empire => _empire;

  final int? _federation;
  int? get federation => _federation;

  final int? _cqc;
  int? get cqc => _cqc;

  /// The name of the rank that went up (the journal field, e.g. `Combat`) and
  /// its new value; `null` if the event names none.
  (String, int)? get promoted {
    for (final key in const [
      'Combat',
      'Trade',
      'Explore',
      'Soldier',
      'Exobiologist',
      'Empire',
      'Federation',
      'CQC',
    ]) {
      final value = JournalFields(rawJson).integer(key);
      if (value != null) return (key, value);
    }
    return null;
  }

  PlayerJournalPromotionEventRecord({
    required super.timestamp,
    final int? combat,
    final int? trade,
    final int? explore,
    final int? soldier,
    final int? exobiologist,
    final int? empire,
    final int? federation,
    final int? cqc,
  }) : _combat = combat,
       _trade = trade,
       _explore = explore,
       _soldier = soldier,
       _exobiologist = exobiologist,
       _empire = empire,
       _federation = federation,
       _cqc = cqc,
       super(event: PlayerJournalPromotionEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalPromotionEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalPromotionEventRecord(
      timestamp: timestamp,
      combat: f.integer('Combat'),
      trade: f.integer('Trade'),
      explore: f.integer('Explore'),
      soldier: f.integer('Soldier'),
      exobiologist: f.integer('Exobiologist'),
      empire: f.integer('Empire'),
      federation: f.integer('Federation'),
      cqc: f.integer('CQC'),
    );
  }
}
