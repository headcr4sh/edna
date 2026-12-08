import 'package:edna/player_journal/player_journal.dart';

class PlayerJournalCarrierNameChangeEventRecord
    extends PlayerJournalEventRecord {
  static const type = 'CarrierNameChange';

  final int? _carrierid;
  int? get carrierid => _carrierid;

  final String? _name;
  String? get name => _name;

  final String? _callsign;
  String? get callsign => _callsign;

  PlayerJournalCarrierNameChangeEventRecord({
    required super.timestamp,
    this._carrierid,
    this._name,
    this._callsign,
  }) : super(event: PlayerJournalCarrierNameChangeEventRecord.type);
}
