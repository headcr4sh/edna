import 'package:edna/player_journal/player_journal.dart';

/// The commander died. A single killer is named in the fields, a wing of
/// killers in [killers].
class PlayerJournalDiedEventRecord extends PlayerJournalEventRecord {
  static const type = 'Died';

  final String? _killerName;
  String? get killerName => _killerName;

  final String? _killerNameLocalised;

  /// [killerName] as the player sees it, falling back to the raw value.
  String? get killerNameLocalised => _killerNameLocalised ?? _killerName;

  final String? _killerShip;
  String? get killerShip => _killerShip;

  final String? _killerRank;
  String? get killerRank => _killerRank;

  final List<Killer> _killers;
  List<Killer> get killers => _killers;

  PlayerJournalDiedEventRecord({
    required super.timestamp,
    final String? killerName,
    final String? killerNameLocalised,
    final String? killerShip,
    final String? killerRank,
    final List<Killer> killers = const [],
  }) : _killerName = killerName,
       _killerNameLocalised = killerNameLocalised,
       _killerShip = killerShip,
       _killerRank = killerRank,
       _killers = killers,
       super(event: PlayerJournalDiedEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalDiedEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalDiedEventRecord(
      timestamp: timestamp,
      killerName: f.string('KillerName'),
      killerNameLocalised: f.string('KillerName_Localised'),
      killerShip: f.string('KillerShip'),
      killerRank: f.string('KillerRank'),
      killers: [
        for (final k in f.objects('Killers') ?? const <Map<String, dynamic>>[])
          Killer(k),
      ],
    );
  }
}
