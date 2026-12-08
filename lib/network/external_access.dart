import 'package:flutter/foundation.dart' show kIsWeb;

/// Thrown when a client instance tries to talk to anything but its server.
class ExternalAccessDenied implements Exception {
  const ExternalAccessDenied(this.what);

  final String what;

  @override
  String toString() =>
      'Client instances only talk to their E.D.N.A. server, '
      'not to $what.';
}

/// Whether this instance may talk to services on the internet itself.
///
/// Instances in client mode (and the browser app, which is one) talk to their
/// server alone: whatever they show of the outside world - the status of the
/// Elite Dangerous servers, Frontier logins - comes over that connection.
/// Every code path that reaches out calls [require] first, so that a client
/// cannot do it by accident.
abstract final class ExternalAccess {
  static bool _allowed = !kIsWeb;

  static bool get allowed => _allowed;

  /// Set when the mode of this instance is known, see `EdnaActions.configure`.
  static set allowed(final bool value) => _allowed = value && !kIsWeb;

  /// Throws [ExternalAccessDenied] unless this instance may talk to [what].
  static void require(final String what) {
    if (!_allowed) {
      throw ExternalAccessDenied(what);
    }
  }
}
