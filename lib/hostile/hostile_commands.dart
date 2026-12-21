import 'package:edna/hostile/hostile_model.dart' show HostileOp;
import 'package:edna/network/protocol.dart' show HostileRequestMessage;
import 'package:edna/status/session_storage.dart';

/// Where requests about hostile commanders go: to the server on clients,
/// which keeps them, else to this instance.
class HostileCommands {
  HostileCommands._();

  static final HostileCommands instance = HostileCommands._();

  Future<void> Function(HostileRequestMessage request)? remote;

  /// No longer counts [name] as hostile.
  Future<void> clear(final String name) =>
      _run(HostileRequestMessage(HostileOp.clear, {'name': name}));

  /// No longer lists [name] as a friend.
  Future<void> forgetFriend(final String name) =>
      _run(HostileRequestMessage(HostileOp.forgetFriend, {'name': name}));

  Future<void> _run(final HostileRequestMessage request) async {
    final send = remote;
    if (send != null) return send(request);
    SessionStorage().handleHostile(request);
  }
}
