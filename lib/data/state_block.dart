import 'dart:convert' show jsonEncode;

/// One block of the state of the game - the ship, the missions - and whether
/// it changed.
///
/// Two values are the same if they say the same as JSON, the form in which
/// they travel: so a model needs no `==` over all its fields, which would
/// miss the next one added. The JSON is made once per [update], and kept for
/// those who pass it on.
final class StateBlock<T> {
  StateBlock(this._value, this._toJson);

  final Object? Function(T value) _toJson;
  T _value;
  Object? _json;
  String? _text;
  int _revision = 0;

  T get value => _value;

  /// Takes over [value] without looking whether it is another one.
  set value(final T value) {
    _value = value;
    _json = _text = null;
    _revision++;
  }

  /// Counts the changes: as long as it stays the same, so does [value].
  int get revision => _revision;

  /// [value] as JSON, the same object until the next change. Not to be
  /// written to.
  Object? get json => _json ??= _toJson(_value);

  /// [json] as text.
  String get text => _text ??= jsonEncode(json);

  /// Takes over [value] if it says something else, returns whether it did.
  bool update(final T value) {
    final json = _toJson(value);
    final text = jsonEncode(json);
    if (text == this.text) return false;
    _value = value;
    _json = json;
    _text = text;
    _revision++;
    return true;
  }
}
