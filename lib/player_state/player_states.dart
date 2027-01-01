import 'package:edna/player_state/player_state.dart';

/// The state of every commander the journal told of, and how far it is read
/// into them. Made by `PlayerStateStore`, filled by `VisitedSystems`.
class PlayerStates {
  PlayerStates({
    final Map<String, PlayerState>? commanders,
    Map<String, DateTime>? createdAt,
    this.current,
    this.position,
  }) : commanders = commanders ?? {},
       createdAt = createdAt ?? {};

  /// By Frontier ID.
  final Map<String, PlayerState> commanders;

  /// Only an explicit NewCommander establishes the start of a career.
  final Map<String, DateTime> createdAt;

  void forget(String fid) {
    commanders.remove(fid);
    createdAt.remove(fid);
    if (current == fid) current = null;
  }

  /// Who played last.
  String? current;

  /// The journal file and how much of it is in the states.
  (String, int)? position;

  /// When the reading of all journals which is under way began: a state made
  /// before is made anew from there.
  int? since;

  PlayerState? get state => commanders[current];

  /// Takes the event [json] of the commander [fid], see [PlayerState.apply].
  Set<PlayerPart> apply(
    final String fid,
    final Map<String, dynamic> json, [
    final Map<String, dynamic>? file,
  ]) => _of(fid).apply(json, file);

  /// See [PlayerState.logIn]; [previous] played before in the same log.
  void logIn(final String fid, [final String? previous]) {
    commanders[previous]?.logOut();
    _of(fid).logIn();
  }

  PlayerState _of(final String fid) {
    // What came before the commander was known is theirs.
    if (current == '' && fid != '') {
      commanders[fid] ??= commanders['']!;
      commanders.remove('');
    }
    current = fid;
    final state = commanders[fid] ??= PlayerState();
    final since = this.since;
    if (since != null && (state.built ?? 0) < since) {
      state
        ..clear()
        ..built = since;
    }
    return state;
  }
}
