import 'dart:convert' show jsonDecode, jsonEncode, utf8;

import 'package:crypto/crypto.dart' show sha256;

/// How the state of the game (`GameStateMessage`) gets from a server to its
/// clients without being sent as a whole after every change.
///
/// The state is cut into blocks: its fields, and every entry of `journal` and
/// `sections` by itself (`sections/ship`). A client connects with [query],
/// says which blocks it still has from an earlier connection - by their tag, a
/// hash of their content - and gets the others. From then on it gets patches
/// of the blocks which changed, see [diffJson].
///
/// Clients which do not ask for this (older versions) get complete states.
abstract final class GameStateSync {
  /// The query of the address a client connects to in order to get deltas. The
  /// server has to know before it greets the client; older ones ignore it and
  /// send complete states.
  static const Map<String, String> query = {'state': 'delta'};

  static bool isRequestedBy(final Uri uri) =>
      uri.queryParameters['state'] == 'delta';

  static const String _requestType = 'stateSync';
  static const String _deltaType = 'gameStateDelta';

  /// The fields whose entries are blocks of their own.
  static const List<String> _split = ['journal', 'sections'];

  /// The tags of the blocks the client has, by name, if [message] is its
  /// request for the state; otherwise `null`.
  static Map<String, String>? tryDecodeRequest(final String message) {
    if (!message.startsWith('{"type":"$_requestType"')) return null;
    try {
      if (jsonDecode(message) case {'have': final Map<String, Object?> have}) {
        return {
          for (final e in have.entries)
            if (e.value case final String tag) e.key: tag,
        };
      }
    } on FormatException {
      // Not a request.
    }
    return null;
  }
}

/// The state as the clients of a server have it.
class GameStateSender {
  /// The blocks, encoded.
  Map<String, String> _blocks = {};
  final Map<String, String> _tags = {};

  /// What the blocks were encoded from: most are the same object as before,
  /// see `StateBlock.json`, and need not be encoded again.
  Map<String, Object?> _sources = {};

  /// Forgets everything: nobody listens any more.
  void clear() {
    _blocks = {};
    _sources = {};
    _tags.clear();
  }

  /// Takes over [state] (`GameStateMessage.toJson`). Returns the message which
  /// brings clients from the previous state to this one, `null` if they are
  /// the same. An object in it which was in the previous state must not have
  /// been written to since: it counts as unchanged.
  String? update(final Map<String, Object?> state) {
    final sources = <String, Object?>{
      for (final e in state.entries)
        if (GameStateSync._split.contains(e.key))
          for (final part in (e.value! as Map<String, Object?>).entries)
            '${e.key}/${part.key}': part.value
        else if (e.key != 'type')
          e.key: e.value,
    };
    final next = <String, String>{
      for (final MapEntry(key: name, :value) in sources.entries)
        name: switch (_blocks[name]) {
          final block? when identical(value, _sources[name]) => block,
          _ => jsonEncode(value),
        },
    };
    final set = <String, String>{};
    for (final MapEntry(key: name, value: block) in next.entries) {
      final old = _blocks[name];
      if (old == block) continue;
      _tags[name] = '${sha256.convert(utf8.encode(block))}'.substring(0, 16);
      set[name] = _entry(name, block, old: old);
    }
    final gone = [
      for (final name in _blocks.keys)
        if (!next.containsKey(name)) name,
    ];
    gone.forEach(_tags.remove);
    _blocks = next;
    _sources = sources;
    return set.isEmpty && gone.isEmpty ? null : _message(set, gone);
  }

  /// The message which brings a client that has the blocks [have] (their tags
  /// by name) to the current state.
  String answer(final Map<String, String> have) => _message(
    {
      for (final e in _blocks.entries)
        if (have[e.key] != _tags[e.key]) e.key: _entry(e.key, e.value),
    },
    [
      for (final name in have.keys)
        if (!_blocks.containsKey(name)) name,
    ],
  );

  /// The tag and the patch of a block - all of it if there is no [old] one or
  /// the patch would not be smaller.
  String _entry(final String name, final String block, {final String? old}) {
    var patch = '{"v":$block}';
    if (old != null) {
      final diff = jsonEncode(diffJson(jsonDecode(old), jsonDecode(block)));
      if (diff.length < patch.length) patch = diff;
    }
    return '["${_tags[name]}",$patch]';
  }

  // Put together by hand: the blocks are encoded already.
  static String _message(
    final Map<String, String> set,
    final List<String> gone,
  ) =>
      '{"type":"${GameStateSync._deltaType}","set":{'
      '${set.entries.map((e) => '${jsonEncode(e.key)}:${e.value}').join(',')}'
      '},"gone":${jsonEncode(gone)}}';
}

/// The state as a client got it. Kept while the server cannot be reached, so
/// that only what changed meanwhile has to be sent again.
class GameStateReceiver {
  final Map<String, Object?> _blocks = {};
  final Map<String, String> _tags = {};

  /// Asks the server for what is missing here, on every new connection.
  String request() =>
      jsonEncode({'type': GameStateSync._requestType, 'have': _tags});

  static bool isDelta(final String message) =>
      message.startsWith('{"type":"${GameStateSync._deltaType}"');

  /// Applies the delta [message] and returns the state it leads to, as
  /// `GameStateMessage.fromJson` reads it; `null` if it does not fit what is
  /// here. Everything is forgotten then and has to be asked for again, see
  /// [request].
  Map<String, Object?>? apply(final String message) {
    try {
      final delta = jsonDecode(message) as Map<String, Object?>;
      final set = delta['set']! as Map<String, Object?>;
      for (final MapEntry(key: name, value: entry) in set.entries) {
        final [tag as String, patch] = entry! as List<Object?>;
        _blocks[name] = patchJson(_blocks[name], patch);
        _tags[name] = tag;
      }
      for (final name in delta['gone']! as List<Object?>) {
        _blocks.remove(name);
        _tags.remove(name);
      }
    } on Object {
      _blocks.clear();
      _tags.clear();
      return null;
    }
    final state = <String, Object?>{
      for (final field in GameStateSync._split) field: <String, Object?>{},
    };
    for (final MapEntry(key: name, value: block) in _blocks.entries) {
      final slash = name.indexOf('/');
      if (slash < 0) {
        state[name] = block;
      } else {
        (state[name.substring(0, slash)]! as Map<String, Object?>)[name
                .substring(slash + 1)] =
            block;
      }
    }
    return state;
  }
}

/// What turns the JSON value [old] into [next], `null` if they are the same:
///  * `{"v": value}`: another value.
///  * `{"m": {key: patch}, "o": [keys]}`: an object, with patches of the
///    fields which are new or changed. `o` lists all keys in their order if
///    fields went or did not come last.
///  * `{"l": [...]}`: a list, put together of `[from, count]` (elements of the
///    old one) and `[[...]]` (new elements). So lists which grow, or of which
///    only the latest entries are kept, cost no more than what is new.
Object? diffJson(final Object? old, final Object? next) {
  if (old is Map<String, Object?> && next is Map<String, Object?>) {
    final changed = <String, Object?>{};
    for (final MapEntry(:key, :value) in next.entries) {
      final patch = old.containsKey(key)
          ? diffJson(old[key], value)
          : {'v': value};
      if (patch != null) changed[key] = patch;
    }
    final keys = {...old.keys, ...next.keys}.toList();
    final wanted = next.keys.toList();
    var sameKeys = keys.length == wanted.length;
    for (var i = 0; sameKeys && i < keys.length; i++) {
      sameKeys = keys[i] == wanted[i];
    }
    if (sameKeys && changed.isEmpty) return null;
    return {'m': changed, if (!sameKeys) 'o': wanted};
  }
  if (old is List<Object?> && next is List<Object?>) {
    return _diffList(old, next);
  }
  return old == next && (old is int) == (next is int) ? null : {'v': next};
}

Object? _diffList(final List<Object?> old, final List<Object?> next) {
  final before = [for (final e in old) jsonEncode(e)];
  final places = <String, int>{
    for (var i = before.length - 1; i >= 0; i--) before[i]: i,
  };
  final parts = <List<Object?>>[];
  // Where the next element is expected: behind the previous one.
  var expected = 0;
  // The end of the old elements the last part takes, -1 if it has new ones.
  var end = -1;
  List<Object?>? added;
  for (final element in next) {
    final text = jsonEncode(element);
    final place = expected < before.length && before[expected] == text
        ? expected
        : places[text];
    if (place == null) {
      if (added == null) parts.add([added = <Object?>[]]);
      added.add(element);
      end = -1;
      expected++;
      continue;
    }
    added = null;
    if (place == end) {
      parts.last[1] = (parts.last[1]! as int) + 1;
    } else {
      parts.add([place, 1]);
    }
    end = expected = place + 1;
  }
  final same =
      old.length == next.length &&
      (old.isEmpty ||
          parts.length == 1 && parts.first.length == 2 && parts.first[0] == 0);
  return same ? null : {'l': parts};
}

/// Applies a [patch] of [diffJson] to [old], which is left as it is. Throws if
/// they do not fit.
Object? patchJson(final Object? old, final Object? patch) {
  switch (patch) {
    case {'v': final value}:
      return value;
    case {'m': final Map<String, Object?> changed}:
      final from = old! as Map<String, dynamic>;
      final all = <String, dynamic>{
        ...from,
        for (final e in changed.entries) e.key: patchJson(from[e.key], e.value),
      };
      return switch (patch['o']) {
        final List<Object?> keys => <String, dynamic>{
          for (final key in keys) key! as String: all[key],
        },
        _ => all,
      };
    case {'l': final List<Object?> parts}:
      final from = old! as List<dynamic>;
      return <dynamic>[
        for (final part in parts)
          ...switch (part) {
            [final int start, final int count] => from.getRange(
              start,
              start + count,
            ),
            [final List<Object?> added] => added,
            _ => throw const FormatException('Unknown part of a list'),
          },
      ];
    default:
      throw const FormatException('Unknown patch');
  }
}
