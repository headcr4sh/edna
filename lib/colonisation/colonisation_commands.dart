import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/network/protocol.dart' show ColonisationRequestMessage;
import 'package:edna/status/session_storage.dart';

/// Where requests about the colonisation state go: to the server on clients,
/// which reads the journal and keeps the state, else to this instance.
class ColonisationCommands {
  ColonisationCommands._();

  static final ColonisationCommands instance = ColonisationCommands._();

  Future<void> Function(ColonisationRequestMessage request)? remote;

  Future<void> run(
    final ColonisationOp op, [
    final Map<String, Object?> params = const {},
  ]) {
    final request = ColonisationRequestMessage(op, params);
    final send = remote;
    return send != null
        ? send(request)
        : SessionStorage().colonisationPart.handle(request);
  }
}
