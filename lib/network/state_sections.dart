/// One block of state the server sends its clients with every game state, see
/// [StateSections].
final class StateSection {
  const StateSection({
    required this.name,
    required this.produce,
    required this.apply,
  });

  /// The key of the block in `GameStateMessage.sections`.
  final String name;

  /// The block as JSON, on the server; `null` while there is nothing to tell.
  final Object? Function() produce;

  /// Takes the block over, on a client; `null` when the server sent none -
  /// it knows nothing, or is too old to know the block.
  final void Function(Object? json) apply;
}

/// The blocks of state beyond the fixed fields of `GameStateMessage`, e.g.
/// the missions of the player.
///
/// A feature registers its block once; the server puts what [produceAll]
/// returns into every game state, and a client hands what arrives to
/// [applyAll]. So a new monitor needs no new field in the protocol - and
/// clients ignore blocks they do not know, servers leave out blocks they do
/// not have.
///
/// Clients are only sent what changed in a block, see `GameStateSync`, but all
/// blocks are built for every comparison, and older clients get them as a
/// whole: a block should stay small - a few dozen kilobytes.
class StateSections {
  StateSections();

  static final StateSections instance = StateSections();

  final Map<String, StateSection> _sections = {};

  /// Registers [section]; a section of the same name is replaced.
  void register(final StateSection section) =>
      _sections[section.name] = section;

  Iterable<String> get names => _sections.keys;

  /// Every registered block which has something to tell, by name.
  Map<String, Object?> produceAll() => {
    for (final section in _sections.values) section.name: ?section.produce(),
  };

  /// Hands the block [name] what is known of it, see [StateSection.apply].
  void apply(final String name, final Object? json) =>
      _sections[name]?.apply(json);

  /// Hands every registered block its part of [sections] - `null` for the
  /// blocks which are missing, as the server knows nothing about them.
  void applyAll(final Map<String, Object?>? sections) {
    for (final section in _sections.values) {
      section.apply(sections?[section.name]);
    }
  }
}
