import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/network/state_sections.dart' show StateSection;

/// A block of the state which the server sends its clients under [name], see
/// [StateSection].
final class SharedBlock<T> extends StateBlock<T> {
  SharedBlock(
    this.name,
    super.empty,
    super.toJson,
    this._fromJson, {
    this._isEmpty,
  }) : _empty = empty;

  final String name;
  final T _empty;
  final T Function(Object? json) _fromJson;

  /// Which values are not worth telling the clients.
  final bool Function(T value)? _isEmpty;

  /// Goes back to the value it had at first; returns whether it was another.
  bool clear() => update(_empty);

  late final section = StateSection(
    name: name,
    produce: () => (_isEmpty?.call(value) ?? false) ? null : json,
    apply: (json) => update(_fromJson(json)),
  );
}
