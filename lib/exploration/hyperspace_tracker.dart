import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/player_journal/player_journal.dart';

/// The hyperspace jump in progress, from the FSD countdown to arrival.
class HyperspaceTracker {
  /// The latest hyperspace countdown which has not ended or been cancelled.
  HyperspaceLeg? _jump;
  HyperspaceLeg? get jump => _jump;
  set jump(HyperspaceLeg? leg) {
    _jump = leg;
    exploration = null;
  }

  JumpExploration? exploration;

  void clear() => jump = null;

  /// Applies a journal event and returns whether the active jump changed.
  bool apply(
    final PlayerJournalEventRecord event,
    final HyperspaceLeg? Function(PlayerJournalStartJumpEventRecord) resolve,
  ) {
    final previous = jump;
    if (previous != null && event.timestamp.isBefore(previous.startedAt)) {
      return false;
    }
    if (event is PlayerJournalStartJumpEventRecord) {
      jump = event.jumpType == 'Hyperspace' ? resolve(event) : null;
    } else {
      switch (event.event) {
        case 'FSDJump' ||
            'CarrierJump' ||
            'Location' ||
            'SupercruiseEntry' ||
            'SupercruiseExit' ||
            'Interdicted' ||
            'Docked' ||
            'Died' ||
            'LoadGame' ||
            'Shutdown':
          clear();
      }
    }
    return previous != jump;
  }

  /// Clears an abandoned countdown when the local status shows an idle drive.
  bool applyStatus(final Status status) {
    final jump = this.jump;
    if (jump == null) return false;
    if (status.online && status.timestamp.isAfter(jump.startedAt)) {
      if (status.fsdCharging ||
          status.fsdHyperdriveCharging ||
          status.inHyperspace) {
        return false;
      }
    } else if (DateTime.now().difference(jump.startedAt) <
        const Duration(minutes: 1)) {
      // Without a newer status, allow time for the journal to report arrival.
      return false;
    }
    clear();
    return true;
  }
}
