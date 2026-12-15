import 'package:edna/player_journal/journal_event_catalogue.dart';
import 'package:edna/system_map/scan_events.dart';

/// Travel reported while remotely crewing another ship belongs to its pilot.
/// Only the guest's own crew events can establish this. A host sees
/// CrewMemberJoins instead, and physical passengers really do travel.
final class JournalTelepresence {
  JournalTelepresence({this.active = false});

  bool active;

  /// Context needed even by readers which only decode selected events.
  static const events = {
    'JoinACrew',
    'ChangeCrewRole',
    'QuitACrew',
    'LoadGame',
    'Commander',
    'NewCommander',
    'Shutdown',
    'Fileheader',
  };

  /// Consume each record in journal order, including during replay.
  bool ignores(Map<String, dynamic> json) {
    final name = json['event'];
    switch (name) {
      case 'JoinACrew':
        active = json['Telepresence'] == true;
      case 'ChangeCrewRole':
        if (json['Telepresence'] case final bool remote) active = remote;
      // QuitACrew can omit Telepresence. After a crash it can be missing
      // altogether, in which case the next session starts on our own ship.
      case 'QuitACrew' ||
          'LoadGame' ||
          'Commander' ||
          'NewCommander' ||
          'Shutdown':
      case 'Fileheader' when json['part'] == 1:
        active = false;
    }
    if (!active || name is! String) return false;
    // Keep chat, screenshots, payments and independent carrier updates.
    // Scans from the other ship must not be attributed to our last system.
    return journalEventDefinition(name)?.category ==
            JournalEventCategory.travel ||
        storedScanEvents.contains(name) ||
        const {
          'CarrierJump',
          'ApproachSettlement',
          'SupercruiseDestinationDrop',
          'Embark',
          'Disembark',
          'DropshipDeploy',
          'FSSSignalDiscovered',
        }.contains(name);
  }
}
