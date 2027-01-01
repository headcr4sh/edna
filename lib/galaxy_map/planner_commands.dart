import 'package:edna/galaxy_map/planned_route.dart';
import 'package:edna/network/protocol.dart' show PlannerRequestMessage;
import 'package:edna/status/session_storage.dart';

/// Where requests about the planned route go: to the server on clients, which
/// keeps the plan, else to this instance.
class PlannerCommands {
  PlannerCommands._();

  static final PlannerCommands instance = PlannerCommands._();

  /// How a client gets a request to its server; `null` where the plan is kept
  /// by this instance.
  Future<void> Function(PlannerRequestMessage request)? remote;

  Future<void> run(
    final PlannerOp op, [
    final Map<String, Object?> params = const {},
  ]) {
    final request = PlannerRequestMessage(op, params);
    final send = remote;
    return send != null
        ? send(request)
        : SessionStorage().plannerPart.handle(request);
  }
}
