/// Which game the journal is of: its version, and - since game 4.5 - whether
/// the player is in the galaxy or in an instance of its own. What the uploads
/// (EDSM, EDAstro, Inara) need to leave out what is not the
/// live galaxy; EDDN keeps the same in `EddnMessageBuilder`.
final class JournalGame {
  /// `gameversion` of `Fileheader` or `LoadGame`.
  String? version;

  /// The mode `GameModeChange` told: `MainGame`, `Operation` or
  /// `ProvingGrounds` (CQC); `null` before it did, as in older journals.
  String? mode;

  /// Takes one event, in journal order; `true` if the mode changed: where the
  /// player was in one mode says nothing of the other.
  bool track(final Map<String, dynamic> json) {
    switch (json['event']) {
      case 'Fileheader' || 'LoadGame':
        final v = json['gameversion'];
        if (v is String) version = v;
        // A new session of the game starts in the galaxy.
        mode = null;
      case 'GameModeChange':
        final m = json['GameMode'];
        final next = m is String ? m : null;
        if (next == mode) return false;
        mode = next;
        return true;
    }
    return false;
  }

  void clear() => version = mode = null;

  Map<String, Object?> toJson() => {'version': ?version, 'mode': ?mode};

  void restore(final Object? json) {
    final saved = json! as Map;
    version = saved['version'] as String?;
    mode = saved['mode'] as String?;
  }

  bool get isBeta => version?.toLowerCase().contains('beta') ?? false;

  /// The legacy game (Horizons 3.8, before 4.0), as EDDN tells it.
  bool get isLegacy {
    final major = int.tryParse(version?.split('.').first ?? '');
    return major != null && major < 4;
  }

  /// An Operation or CQC - or a mode E.D.N.A. does not know: not the galaxy.
  bool get isIsolated => mode != null && mode != 'MainGame';

  /// Whether what happens now happens in the live galaxy.
  bool get isLive => !isBeta && !isLegacy && !isIsolated;
}
