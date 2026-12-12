import 'package:flutter/foundation.dart' show kIsWeb;

/// Thrown when an instance tries to talk to what it must not: a client to
/// anything but its server, a switched off version to anything at all.
class ExternalAccessDenied implements Exception {
  const ExternalAccessDenied(this.what);

  final String what;

  @override
  String toString() => ExternalAccess.disabled
      ? 'This version of E.D.N.A. is switched off; it does not talk to $what.'
      : 'Client instances only talk to their E.D.N.A. server, '
            'not to $what.';
}

/// Whether this instance may talk to services on the internet itself.
///
/// Instances in client mode (and the browser app, which is one) talk to their
/// server alone: whatever they show of the outside world - the status of the
/// Elite Dangerous servers, Frontier logins - comes over that connection.
/// Every code path that reaches out calls [require] first, so that a client
/// cannot do it by accident; and every request sent by a `LoggingClient`
/// passes [check], which is the last word.
///
/// The only address every instance may ask is the list of the versions
/// allowed to run, [killSwitchUrl]: a version switched off there
/// ([disabled]) talks to nobody else at all, not even to its server.
abstract final class ExternalAccess {
  static bool _allowed = !kIsWeb;

  static bool get allowed => _allowed && !disabled;

  /// Set when the mode of this instance is known, see `EdnaActions.configure`.
  static set allowed(final bool value) => _allowed = value && !kIsWeb;

  /// Whether this version of E.D.N.A. is switched off, see `ClientVersions`.
  static bool disabled = false;

  /// The list of the versions allowed to run, see `ClientVersions`;
  /// published with the website, `website/.well-known/edna/`.
  static final Uri killSwitchUrl = Uri.https(
    'headcr4sh.github.io',
    '/edna/.well-known/edna/client-versions.json',
  );

  /// Whether [url] is [killSwitchUrl], whatever its query.
  static bool isKillSwitch(final Uri url) =>
      url.scheme == killSwitchUrl.scheme &&
      url.host == killSwitchUrl.host &&
      url.path == killSwitchUrl.path;

  /// Throws [ExternalAccessDenied] unless this instance may talk to [what].
  static void require(final String what) {
    if (!allowed) {
      throw ExternalAccessDenied(what);
    }
  }

  /// Throws [ExternalAccessDenied] unless this instance may send a request
  /// to [url]; [ownServer] for requests to the E.D.N.A. server of a client.
  static void check(final Uri url, {final bool ownServer = false}) {
    if (isKillSwitch(url)) return;
    if (disabled || !(ownServer || _allowed)) {
      throw ExternalAccessDenied(url.host);
    }
  }
}
