import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/input/game_action.dart' show GameAction;

/// Protocol of the WebSocket connection between E.D.N.A. server and client
/// instances (`WebsocketServer` on the server side,
/// `WebsocketPlayerJournalEventRecordSource` on the client side).
///
/// Both directions of the connection carry text messages:
///  * server to client: the player journal events, as the JSON objects found in
///    the journal log files, without any additional wrapping.
///  * client to server: [KeyPressMessage]s, asking the server to trigger an
///    action for the player. The server resolves the action against the key
///    bindings of the machine Elite Dangerous runs on and emits the key press
///    there, see `LocalActionEmitter`.
///
/// Messages which cannot be understood - including journal events received by
/// a server - are ignored, so that both directions may be used by either side
/// in later versions. There is no authentication yet: every host which can
/// reach the server can read journal events and trigger actions.
class Protocol {
  /// The field distinguishing the message types.
  static const String typeField = 'type';

  /// The field carrying the name of the action of a [KeyPressMessage].
  static const String actionField = 'action';

  /// The value of [typeField] for [KeyPressMessage]s.
  static const String keyPressType = 'keyPress';
}

/// A request of a client to trigger [action] for the player.
final class KeyPressMessage {
  const KeyPressMessage(this.action);

  /// The action to trigger.
  final GameAction action;

  /// This message as a text message for the WebSocket connection.
  String encode() => jsonEncode(<String, String>{
        Protocol.typeField: Protocol.keyPressType,
        Protocol.actionField: action.bindingName,
      });

  /// Decodes [message], `null` if it is not a request to trigger a known
  /// action - which includes player journal events, messages of other types,
  /// requests for actions this version of E.D.N.A. does not know and anything
  /// that is not JSON at all.
  static KeyPressMessage? tryDecode(final String message) {
    Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) {
      return null;
    }
    if (decoded[Protocol.typeField] != Protocol.keyPressType) {
      return null;
    }
    final name = decoded[Protocol.actionField];
    if (name is! String) {
      return null;
    }
    final action = GameAction.byBindingName(name);
    return action == null ? null : KeyPressMessage(action);
  }

  @override
  bool operator ==(final Object other) =>
      other is KeyPressMessage && other.action == action;

  @override
  int get hashCode => action.hashCode;

  @override
  String toString() => 'KeyPressMessage(${action.bindingName})';
}
