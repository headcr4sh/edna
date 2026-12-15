import 'package:edna/l10n/tr.dart';
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show ChangeNotifier, Listenable, debugPrint;

import '../app_mode.dart' show EdnaAppMode;
import '../app_settings.dart' show EdnaAppSettings;
import 'package:edna/secrets/secrets.dart' show Secrets;
import 'package:shared_preferences/shared_preferences.dart'
    show SharedPreferences;
import '../input/action_emitter.dart' show ActionException;
import 'frontier_cache.dart' show FrontierCache;
import '../network/protocol.dart'
    show AuthRequest, AuthStateMessage, FrontierAuthStatus, Protocol;
import 'frontier_oauth.dart'
    show
        FrontierAuthException,
        FrontierOAuth,
        FrontierSession,
        frontierBuiltInClientId;

/// Delivers login and logout requests to the E.D.N.A. instance which performs
/// them, see [FrontierAuth.configure].
///
/// Implemented by the connection to an E.D.N.A. server, which is the only way
/// an instance in client mode has of reaching the Frontier Auth service, see
/// `WebsocketPlayerJournalEventRecordSource` and `AuthRequestMessage`.
abstract interface class AuthTransport {
  /// Whether requests can currently be delivered.
  bool get isConnected;

  /// The login state the server last told us, `null` as long as it did not tell
  /// us anything - which includes the time while this instance is not
  /// connected.
  AuthStateMessage? get authState;

  /// Notifies about changes of [authState] and [isConnected], `null` if there
  /// is nothing to observe.
  Listenable? get authChanges;

  /// Asks the server to log the player into Frontier, throwing an
  /// `ActionException` if that request cannot be delivered.
  Future<void> requestLogin();

  /// Asks the server to log the player out of Frontier, throwing an
  /// `ActionException` if that request cannot be delivered.
  Future<void> requestLogout();
}

/// Where the Frontier login is kept, see [Secrets]: it holds a refresh token,
/// as good as a password for the Frontier APIs of the player.
const frontierSessionKey = 'frontier.session';

/// The Frontier login of the player, as the user interface of E.D.N.A. sees it.
///
/// Logins are performed by the instance in server mode alone: it is the one
/// which talks to the Frontier Auth service, which holds the tokens of the
/// player and at whose address the browser of the player lands after they
/// entered their credentials there. Instances in client mode ask for a login
/// through an [AuthTransport] and show whatever the server broadcasts, so that
/// no other machine ever sees a token or the secret of the application, see
/// `AuthRequestMessage` and `AuthStateMessage`:
///
/// ```dart
/// final auth = FrontierAuth();
/// ...
/// ListenableBuilder(
///   listenable: auth,
///   builder: (context, _) => auth.state.status == FrontierAuthStatus.loggedIn
///     ? Text('Logged in as ${auth.state.user}')
///     : TextButton(onPressed: auth.login, child: ...),
/// )
/// ```
///
/// The app switches what a [login] does by calling [configure] whenever the
/// mode of the instance changes - the same way `EdnaActions` does it.
class FrontierAuth with ChangeNotifier {
  static final FrontierAuth _instance = FrontierAuth._internal();

  factory FrontierAuth() => _instance;

  static const AuthStateMessage _loggedOut = AuthStateMessage(
    FrontierAuthStatus.loggedOut,
  );

  /// What no instance can log in with, phrased for players.
  static AuthStateMessage get _cannotLogIn => AuthStateMessage(
    FrontierAuthStatus.failed,
    message: tr(
      'This E.D.N.A. instance cannot log into Frontier. Start the E.D.N.A. '
      'server on the machine Elite Dangerous runs on and log in there or '
      'from a client.',
    ),
  );

  /// The OAuth2 client of Frontier, only set in server mode.
  FrontierOAuth? _oauth;

  /// Whether [_oauth] was made from the preferences, and is made again when
  /// they change, see [_currentOAuth].
  bool _oauthOfSettings = false;

  /// The login of the player of this machine, server mode only.
  FrontierSession? _session;

  /// The connection to the server which performs the logins, client mode only.
  AuthTransport? _transport;

  /// Where the browser of a player has to land after they logged in, server
  /// mode only.
  List<String> Function()? _redirectEndpoints;

  /// Tells connected clients about a new login state, server mode only.
  void Function(AuthStateMessage state)? _broadcast;

  Listenable? _changes;

  AuthStateMessage _state = _loggedOut;

  FrontierAuth._internal();

  /// How far the login of the player has come - on this instance in server
  /// mode, on the server of this instance in client mode.
  AuthStateMessage get state => _state;

  /// The tokens of the logged in player, `null` if nobody is logged in here.
  ///
  /// Code which talks to the Frontier APIs needs [accessToken] instead, which
  /// also keeps the tokens fresh.
  FrontierSession? get session => _session;

  /// Whether this instance performs logins itself instead of asking a server.
  bool get isServer => _oauth != null;

  /// Whether this instance can start a login: a client always can (its server
  /// says whether that works), a server only with a client id, see
  /// `EdnaAppSettings.frontierLoginClientId`.
  bool get hasClientId => _oauthOfSettings
      ? EdnaAppSettings().frontierLoginClientId != null
      : _oauth?.clientId.isNotEmpty ?? true;

  /// Decides what [login] and [logout] do, releasing what the previous mode
  /// needed.
  ///
  /// [transport] is what an instance in client mode sends its requests to. For
  /// an instance in server mode, [redirectEndpoints] names the `host:port`
  /// combinations its WebSocket server can be reached under - see
  /// `WebsocketServer.reachableEndpoints` - and [broadcast] hands the login
  /// state to the connected clients.
  ///
  /// [oauth] builds the client talking to Frontier and is only there for tests.
  void configure(
    final EdnaAppMode mode, {
    final AuthTransport? transport,
    final List<String> Function()? redirectEndpoints,
    final void Function(AuthStateMessage state)? broadcast,
    final FrontierOAuth Function()? oauth,
  }) {
    _changes?.removeListener(_onServerStateChanged);
    final previous = _oauth;

    _transport = mode == EdnaAppMode.client ? transport : null;
    _redirectEndpoints = redirectEndpoints;
    _broadcast = broadcast;
    _oauthOfSettings = mode == EdnaAppMode.server && oauth == null;
    _oauth = mode == EdnaAppMode.server
        ? (oauth?.call() ?? _oauthFromSettings())
        : null;
    _changes = _transport?.authChanges;
    _changes?.addListener(_onServerStateChanged);

    if (mode == EdnaAppMode.server) {
      unawaited(_restoreSession());
    } else {
      _session = null;
      _publish(_transport?.authState ?? _loggedOut, toClients: false);
    }

    debugPrint(
      'E.D.N.A. Frontier: ${isServer ? 'server' : 'client'} side of '
      'the Frontier login, transport $_transport',
    );
    previous?.close();
  }

  /// Starts a Frontier login.
  ///
  /// A server instance asks Frontier for the address of its login page and
  /// shows it to every E.D.N.A. instance until the player finished there, see
  /// [handleCallback]. A client instance asks its server to do that.
  Future<void> login() async {
    final oauth = _currentOAuth();
    if (oauth == null) {
      return _askServer((final transport) => transport.requestLogin());
    }
    try {
      if (oauth.clientId.isEmpty) {
        throw FrontierAuthException(
          tr(
            'This build of E.D.N.A. has no Frontier client id. Enter one in '
            'the Frontier preferences of the E.D.N.A. server.',
          ),
        );
      }
      _publish(
        AuthStateMessage(
          FrontierAuthStatus.awaitingLogin,
          loginUrl: oauth.loginUrl(redirectUri: _redirectUri()),
        ),
      );
    } on Object catch (error) {
      _fail(error);
    }
  }

  /// Ends the login of the player.
  ///
  /// A server instance throws its tokens away, a client asks its server to do
  /// it. Nothing is remembered of the player afterwards, see [_saveSession].
  Future<void> logout() async {
    final oauth = _oauth;
    if (oauth == null) {
      return _askServer((final transport) => transport.requestLogout());
    }
    _saveSession(null);
    _publish(_loggedOut);
  }

  /// Forgets a login which is waiting for the player without telling Frontier
  /// anything: nothing was sent but a link.
  void cancelLogin() {
    _publish(_loggedOut);
  }

  /// Handles the redirect the Frontier Auth service sent to this instance after
  /// the player logged in, and tells every connected client how it went.
  ///
  /// [query] are the query parameters of that redirect, see
  /// [FrontierOAuth.completeLogin]. The returned text is what the player reads
  /// in the browser.
  Future<String> handleCallback(final Map<String, String> query) async {
    final oauth = _oauth;
    if (oauth == null) {
      return _messageOf(_cannotLogIn);
    }
    try {
      final session = await oauth.completeLogin(query);
      _saveSession(session);
      _publish(
        AuthStateMessage(FrontierAuthStatus.loggedIn, user: session.user),
      );
      return tr(
        'Logged in as {user} - you can close this tab and start using '
        'E.D.N.A.',
        {'user': session.user ?? tr('<unknown>')},
      );
    } on Object catch (error) {
      _fail(error);
      return tr('That did not work: {reason}', {'reason': _messageOf(_state)});
    }
  }

  /// Ends the login because Frontier says the account has no Elite Dangerous
  /// game account (HTTP 422 from the Companion API), and tells the player so
  /// once: nothing is asked of Frontier until they log in again.
  void endWithoutGameAccount() {
    if (_oauth == null || _session == null) {
      return;
    }
    _saveSession(null);
    _publish(
      AuthStateMessage(
        FrontierAuthStatus.failed,
        message: tr(
          'This Frontier account has no Elite Dangerous game account. Log in '
          'with the account the game is played with.',
        ),
      ),
    );
  }

  /// Does what a connected client asked for, see [AuthRequestMessage].
  Future<void> handleAuthRequest(final AuthRequest request) =>
      request == AuthRequest.login ? login() : logout();

  /// An access token for the Frontier APIs of the logged in player, `null` if
  /// there is none.
  ///
  /// Frontier access tokens are short lived, so a fresh one is fetched with the
  /// refresh token of the player once the old one ran out; a login which cannot
  /// be renewed ends here.
  Future<String?> accessToken() async {
    final session = _session;
    if (session == null) {
      return null;
    }
    return (session.isExpired ? await _renew(session) : session)?.accessToken;
  }

  /// A new access token even if the old one has not run out yet: for an API
  /// which refused the old one (HTTP 401). `null` if the login is over.
  Future<String?> renewedAccessToken() async {
    final session = _session;
    if (session == null) return null;
    return (await _renew(session))?.accessToken;
  }

  /// The address Frontier is to send the browser of a player back to, `null`
  /// while no browser can reach this instance, see [_redirectUri].
  ///
  /// This has to be registered for the client id of this installation at
  /// Frontier and the browser has to be able to reach it, which for a
  /// standalone E.D.N.A. server means a browser in the same network.
  /// shortcut: only the first address of the server is used and only plain
  /// HTTP, upgrade when Frontier accepts more than one redirect URI or E.D.N.A.
  /// learns to talk to a relay of its own.
  /// The address Frontier sends the player back to.
  ///
  /// Frontier only accepts `https` and only ever the *one* redirect URI
  /// registered for a client id, and the id E.D.N.A. ships with is registered
  /// for its own loopback: players configure nothing, but the browser opening
  /// the login page has to run on the machine this server runs on and has to
  /// accept the self-signed certificate of it once. Who registered a client id
  /// for another address enters that address in the preferences, see [login].
  String? get redirectUri {
    // The built-in client id is registered for the loopback, nothing else.
    final configured = frontierBuiltInClientId == null
        ? EdnaAppSettings().frontierRedirectUri
        : '';
    if (configured.isNotEmpty) {
      return configured;
    }
    final endpoint = _redirectEndpoints?.call().firstOrNull;
    if (endpoint == null) {
      return null;
    }
    // Only the port of the endpoint matters, the address it was reached at
    // differs from install to install and no registration would fit all.
    return 'https://localhost:${Uri.parse('http://$endpoint').port}'
        '${Protocol.authCallbackPath}';
  }

  String _redirectUri() {
    final uri = redirectUri;
    if (uri == null) {
      // The server only listens at port 7500, the one the redirect address
      // is registered for: without it, it does not run at all.
      throw FrontierAuthException(
        tr(
          'The E.D.N.A. server is not running, so it cannot receive the '
          'login at Frontier. Most likely another program uses port 7500, '
          'which E.D.N.A. needs: close that program and restart E.D.N.A.',
        ),
      );
    }
    return uri;
  }

  /// The session stored for this machine, if there is one and if it can still
  /// be used, see [FrontierOAuth.refresh].
  Future<void> _restoreSession() async {
    final secrets = Secrets.instance;
    await secrets.load(await SharedPreferences.getInstance(), const [
      frontierSessionKey,
    ]);
    final stored = secrets[frontierSessionKey];
    FrontierSession? session;
    if (stored != null && stored.isNotEmpty) {
      try {
        session = FrontierSession.fromJsonString(stored);
      } on Object {
        // Not the login itself: it holds the tokens.
        debugPrint(
          'E.D.N.A. Frontier: dropping the stored login, it cannot be read.',
        );
      }
    }
    if (session == null) {
      _saveSession(null);
      _publish(_loggedOut);
      return;
    }
    if (session.isExpired) {
      // A login which cannot be renewed published its own end already; one
      // whose renewal Frontier postponed is kept, see [_renew].
      _session = session;
      session = await _renew(session) ?? _session;
      if (session == null) {
        return;
      }
    }
    _saveSession(session);
    _publish(AuthStateMessage(FrontierAuthStatus.loggedIn, user: session.user));
  }

  /// A fresh session built from [session] or `null` if the login is over, in
  /// which case nothing of it is kept here any longer.
  ///
  /// Renewals asked for meanwhile wait for the one under way: Frontier
  /// replaces the refresh token with each, so a second one sent along with
  /// it would fail and end the login.
  Future<FrontierSession?> _renew(final FrontierSession session) =>
      _renewing ??= _renewOnce(session).whenComplete(() {
        _renewing = null;
      });

  Future<FrontierSession?>? _renewing;

  Future<FrontierSession?> _renewOnce(final FrontierSession session) async {
    final oauth = _oauth;
    if (oauth == null) {
      return null;
    }
    try {
      final renewed = await oauth.refresh(session);
      // Logged out, or in anew, meanwhile: the renewal is of a login which
      // is over, and must not take the place of what came after it.
      if (!identical(_session, session)) return _session;
      _saveSession(renewed);
      return renewed;
    } on Object catch (error) {
      if (!identical(_session, session)) return _session;
      if (error is FrontierAuthException && error.temporary) {
        // Frontier asked for a pause: the login stays, it is renewed later.
        debugPrint('E.D.N.A. Frontier: renewal postponed: ${error.message}');
        return null;
      }
      debugPrint('E.D.N.A. Frontier: the login cannot be renewed: $error');
      _saveSession(null);
      _publish(_loggedOut);
      return null;
    }
  }

  /// Keeps [session] - or nothing, if the player is logged out - for the next
  /// start of this instance.
  ///
  /// Frontier replaces the refresh token with every renewal, so this has to be
  /// called again for every session which changed. Frontier knows no way to end
  /// a login of a third party application from here (`/revoke` does not exist,
  /// `/logout` only works in a browser logged in at Frontier itself), so
  /// logging out means giving the tokens up.
  void _saveSession(final FrontierSession? session) {
    _session = session;
    if (session == null) {
      // Everything the Frontier APIs told us belongs to the login which is
      // over now.
      unawaited(FrontierCache().clear());
    }
    // In the credential store of the system, see [Secrets].
    unawaited(
      Secrets.instance.write(frontierSessionKey, session?.toJsonString()),
    );
  }

  /// Sends a login or logout request to the server of this instance.
  Future<void> _askServer(
    final Future<void> Function(AuthTransport transport) request,
  ) async {
    final transport = _transport;
    if (transport == null) {
      _publish(_cannotLogIn, toClients: false);
      return;
    }
    try {
      await request(transport);
    } on Object catch (error) {
      _publish(
        AuthStateMessage(
          FrontierAuthStatus.failed,
          message: _messageOfError(error),
        ),
        toClients: false,
      );
    }
  }

  /// What the server says about the login, pulled from [AuthTransport.authState].
  void _onServerStateChanged() {
    _publish(_transport?.authState ?? _loggedOut, toClients: false);
  }

  /// [_oauth], made again if the player changed the client id or its secret
  /// since it was made.
  FrontierOAuth? _currentOAuth() {
    final oauth = _oauth;
    if (oauth == null ||
        !_oauthOfSettings ||
        (oauth.clientId == _clientId() &&
            oauth.clientSecret == _clientSecret())) {
      return oauth;
    }
    oauth.close();
    return _oauth = _oauthFromSettings();
  }

  FrontierOAuth _oauthFromSettings() => FrontierOAuth(
    clientId: _clientId(),
    clientSecret: _clientSecret(),
    cache: FrontierCache(),
  );

  String _clientId() => EdnaAppSettings().frontierLoginClientId ?? '';

  /// The built-in client id is a public one: it logs in without a secret.
  String _clientSecret() => frontierBuiltInClientId == null
      ? EdnaAppSettings().frontierClientSecret
      : '';

  /// Makes [state] the state of this instance and, in server mode, of every
  /// connected client.
  void _publish(final AuthStateMessage state, {final bool toClients = true}) {
    _state = state;
    if (toClients) {
      try {
        _broadcast?.call(state);
      } on Object catch (error) {
        debugPrint(
          'E.D.N.A. Frontier: clients could not be told about the '
          'login: $error',
        );
      }
    }
    notifyListeners();
  }

  /// A failed login which [error] explains.
  void _fail(final Object error) {
    _publish(
      AuthStateMessage(
        FrontierAuthStatus.failed,
        message: _messageOfError(error),
      ),
    );
  }

  /// The message of an exception which is phrased for players, its
  /// representation otherwise.
  static String _messageOfError(final Object error) => switch (error) {
    final FrontierAuthException error => error.message,
    // What the server or the network layer has to say about it is worded for
    // the player already, without the name of the exception class.
    final ActionException error => error.message,
    final Object error => '$error',
  };

  static String _messageOf(final AuthStateMessage state) =>
      state.message ?? tr('The login did not work.');

  @override
  String toString() => 'FrontierAuth(${_state.status.name})';
}
