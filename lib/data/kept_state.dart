/// What one part of E.D.N.A. keeps between runs because the journal alone
/// cannot rebuild it: the factions of a system at the last visit, the codex
/// log. Kept in `galaxy.db`, an entry for each key, see `KeptStateStore`.
abstract interface class KeptState {
  /// All that is kept, by key; empty if it cannot be read. Then nothing is
  /// written until it can.
  Future<Map<String, Object?>> read();

  /// Keeps [json] (encoded now, written soon) as [key]; `null` forgets it.
  void write(final String key, final Object? json);

  /// Completes when what [write] was given is written, or cannot be.
  Future<void> get written;
}
