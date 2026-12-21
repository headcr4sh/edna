import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalMusicEventRecord extends PlayerJournalEventRecord {
  static const type = 'Music';

  /// The track name as written in the journal.
  static const fleetCarrierManagementTrack = 'FleetCarrier_Managment';

  final String _musicTrack;
  String get musicTrack => _musicTrack;

  PlayerJournalMusicEventRecord({
    required super.timestamp,
    required this._musicTrack,
  }) : super(event: PlayerJournalMusicEventRecord.type);
}
