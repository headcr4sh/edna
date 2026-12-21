import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/colonisation/colonisation_tracker.dart'
    show ColonisationOp;
import 'package:edna/galaxy_map/bookmarks.dart' show BookmarkOp;
import 'package:edna/hostile/hostile_model.dart' show HostileOp;
import 'package:edna/galaxy_map/planned_route.dart' show PlannerOp;
import 'package:edna/network/client_display.dart' show ClientDisplay;
import 'package:edna/player_journal/status.dart' show Status;

/// Protocol of the WebSocket connection between E.D.N.A. server and client
/// instances (`WebsocketServer` on the server side,
/// `WebsocketPlayerJournalEventRecordSource` on the client side).
///
/// Both directions of the connection carry text messages:
///  * server to client: [GameStateMessage]s, the complete state of the game -
///    sent on connecting and after every change - and [AuthStateMessage]s, the
///    state of the Frontier login of the server. Player journal events are not
///    sent: clients never see them, only the state they lead to. And a
///    [ClientDisplayMessage] for each client alone: what it is to show.
///  * client to server: [KeyPressMessage]s, asking the server to trigger an
///    action for the player. The server resolves the action against the key
///    bindings of the machine Elite Dangerous runs on and emits the key press
///    there, see `LocalActionEmitter`. And [AuthRequestMessage]s, asking the
///    server to log the player into or out of Frontier.
///
/// The login is performed by the server alone: it is the instance which talks
/// to the Frontier Auth service, holds the tokens of the player and knows the
/// address the browser of the player is redirected to. Clients only ask for a
/// login and show what the server tells them, so that no device but the one
/// the player logs in on ever sees a token.
///
/// Messages which cannot be understood - including journal events received by
/// a server - are ignored, so that both directions may be used by either side
/// in later versions. There is no authentication yet: every host which can
/// reach the server can read journal events, trigger actions and see - or
/// change - the login state of the player.
class Protocol {
  /// The field distinguishing the message types.
  static const String typeField = 'type';

  /// The field carrying the name of the action of a [KeyPressMessage].
  static const String actionField = 'action';

  /// The value of [typeField] for [DeviceNameMessage]s.
  static const String deviceNameType = 'deviceName';

  /// The field carrying the name of a [DeviceNameMessage].
  static const String nameField = 'name';

  /// The operating system of a device, see `ednaOperatingSystem`.
  static const String osField = 'os';

  /// The value of [typeField] for [ClientDisplayMessage]s.
  static const String clientDisplayType = 'clientDisplay';

  /// The value of [typeField] for [KeyPressMessage]s.
  static const String keyPressType = 'keyPress';

  /// The value of [typeField] for [AuthRequestMessage]s.
  static const String authRequestType = 'frontierAuth';

  /// The value of [typeField] for [AuthStateMessage]s.
  static const String authStateType = 'frontierAuthState';

  /// The field carrying what a client wants the server to do about the login.
  static const String requestField = 'request';

  /// The field carrying the status of an [AuthStateMessage].
  static const String statusField = 'status';

  /// The value of [typeField] for [GameStateMessage]s.
  static const String gameStateType = 'gameState';

  /// The field of a [GameStateMessage] telling whether the server is loading.
  static const String loadingField = 'loading';

  /// The field of a [GameStateMessage] telling whether a session is running.
  static const String runningField = 'running';

  /// The field of a [GameStateMessage] carrying the galaxy map.
  static const String galaxyField = 'galaxy';

  /// Maximum number of complete 80 ly cells per [DataKind.galaxyStars] query.
  static const int galaxyCellBatchSize = 32;

  /// The field of a [GameStateMessage] carrying the hold of the ship.
  static const String cargoField = 'cargo';

  /// The field of a [GameStateMessage] carrying the commander (ranks, credits,
  /// reputation, ...). Not `commander`: the journal's `Commander` event is
  /// something else.
  static const String cmdrField = 'cmdr';

  /// The field of a [GameStateMessage] carrying the blocks of state the
  /// features register, see `StateSections`.
  static const String sectionsField = 'sections';

  /// The field of a [GameStateMessage] carrying the wing of the player.
  static const String wingField = 'wing';

  /// The field of a [GameStateMessage] carrying the colours of the HUD.
  static const String hudField = 'hud';

  /// The field of a game state with the status of the Elite Dangerous servers.
  static const String edServerField = 'edServer';

  /// The field of a [GameStateMessage] carrying the system map.
  static const String systemField = 'system';

  /// The field of a [GameStateMessage] carrying the journal documents.
  static const String journalField = 'journal';

  /// The fields of the ship status of a [GameStateMessage].
  static const String onlineField = 'online';
  static const String flagsField = 'flags';
  static const String flags2Field = 'flags2';
  static const String guiFocusField = 'guiFocus';
  static const String statusExtraField = 'extra';

  /// The field carrying the address a player has to open to log in.
  static const String loginUrlField = 'loginUrl';

  /// The field carrying the name of the logged in player.
  static const String userField = 'user';

  /// The field carrying what went wrong, or what a player should read.
  static const String messageField = 'message';

  /// The path on which an E.D.N.A. server expects the redirect of the Frontier
  /// Auth service after the player entered their credentials in a browser.
  ///
  /// This has to be registered as the redirect URI of the OAuth2 client at
  /// Frontier, see `FrontierAuth`.
  static const String authCallbackPath = '/oauth/callback';

  /// The path a browser pairs at: it POSTs `{code, name}` and gets
  /// `{token, id, name, serverName}` back, see `WebClientPairing`.
  static const String webPairPath = '/web/pair';

  /// The value of [typeField] for [WebAuthMessage]s.
  static const String webAuthType = 'webAuth';

  /// The field carrying the token a browser proves it was paired with.
  static const String tokenField = 'token';

  /// The WebSocket close code with which a server ends the connection of a
  /// client it does not know (any more): the client has to be paired again.
  static const int unpairedCloseCode = 1008;

  /// The fingerprint a paired browser is known by: the SHA-256 of its token,
  /// prefixed so that it can never be mistaken for the fingerprint of a
  /// certificate. See [WebAuthMessage].
  static const String webFingerprintPrefix = 'web-';
}

/// The first message of a browser on a WebSocket connection: browsers cannot
/// present a client certificate (and cannot set headers on a WebSocket), so the
/// token they got when they were paired is what they identify with. The server
/// ignores everything else a browser sends until this message was accepted.
final class WebAuthMessage {
  const WebAuthMessage(this.token);

  final String token;

  String encode() => jsonEncode(<String, String>{
    Protocol.typeField: Protocol.webAuthType,
    Protocol.tokenField: token,
  });

  static WebAuthMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null ||
        decoded[Protocol.typeField] != Protocol.webAuthType) {
      return null;
    }
    final token = decoded[Protocol.tokenField];
    return token is String && token.isNotEmpty && token.length <= 256
        ? WebAuthMessage(token)
        : null;
  }
}

/// Decodes a message of the protocol: the JSON object behind [text], `null` if
/// that is not a JSON object at all - which includes the lines of the player
/// journal, since those are only parsed as a whole.
Map<String, Object?>? _jsonObject(final String text) {
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return null;
  }
  return decoded is Map<String, Object?> ? decoded : null;
}

/// Tells the other side of a connection what this device is called now, sent
/// by both servers and clients: on connecting and whenever the player renames
/// the device.
final class DeviceNameMessage {
  const DeviceNameMessage(this.name, {this.os});

  final String name;

  /// The operating system of the device, see `ednaOperatingSystem`; `null`
  /// from older versions.
  final String? os;

  String encode() => jsonEncode(<String, String>{
    Protocol.typeField: Protocol.deviceNameType,
    Protocol.nameField: name,
    Protocol.osField: ?os,
  });

  /// Decodes [message], `null` if it is not a device name.
  static DeviceNameMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null ||
        decoded[Protocol.typeField] != Protocol.deviceNameType) {
      return null;
    }
    final name = decoded[Protocol.nameField];
    final os = decoded[Protocol.osField];
    return name is String && name.trim().isNotEmpty
        ? DeviceNameMessage(name, os: os is String ? os : null)
        : null;
  }
}

/// Tells a client what to show, as chosen for it on the server, see
/// [ClientDisplay]: on connecting and whenever it is changed there.
final class ClientDisplayMessage {
  const ClientDisplayMessage(this.display);

  final ClientDisplay display;

  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: Protocol.clientDisplayType,
    ...display.toJson(),
  });

  /// Decodes [message], `null` if it is not what a client is to show.
  static ClientDisplayMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null ||
        decoded[Protocol.typeField] != Protocol.clientDisplayType) {
      return null;
    }
    return ClientDisplayMessage(ClientDisplay.fromJson(decoded));
  }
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
    final decoded = _jsonObject(message);
    if (decoded == null) {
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

/// What a client asks the E.D.N.A. server to do about the Frontier login.
enum AuthRequest { login, logout }

/// A request of a client to log the player into - or out of - Frontier.
///
/// The request only tells the server what to do; the login itself - the
/// redirect through the Frontier Auth service and the token exchange - happens
/// there and its outcome reaches the client as an [AuthStateMessage].
final class AuthRequestMessage {
  const AuthRequestMessage(this.request);

  /// What the server should do.
  final AuthRequest request;

  /// This message as a text message for the WebSocket connection.
  String encode() => jsonEncode(<String, String>{
    Protocol.typeField: Protocol.authRequestType,
    Protocol.requestField: request.name,
  });

  /// Decodes [text], `null` if it is not a login request - which includes
  /// player journal events and messages of other types.
  static AuthRequestMessage? tryDecode(final String text) {
    final decoded = _jsonObject(text);
    if (decoded == null ||
        decoded[Protocol.typeField] != Protocol.authRequestType) {
      return null;
    }
    final request = AuthRequest.values
        .asNameMap()[decoded[Protocol.requestField]];
    return request == null ? null : AuthRequestMessage(request);
  }

  @override
  bool operator ==(final Object other) =>
      other is AuthRequestMessage && other.request == request;

  @override
  int get hashCode => request.hashCode;

  @override
  String toString() => 'AuthRequestMessage(${request.name})';
}

/// The complete state of the game, as an E.D.N.A. server knows it right now.
///
/// Clients never see the player journal events themselves. They receive this
/// message on connecting and again after every change, so a client which
/// starts late shows the same ship and session state as the server without
/// having to replay anything.
///
/// [journal] holds, per journal event type (e.g. `Location`), the latest
/// document of that type the server has seen - only the types the user
/// interface shows as state, see `SessionStorage`. Clients turn them into the
/// same records the server holds.
final class GameStateMessage {
  const GameStateMessage({
    required this.loading,
    required this.running,
    required this.status,
    required this.journal,
    this.system,
    this.hud,
    this.galaxy,
    this.cargo,
    this.cmdr,
    this.wing,
    this.edServer,
    this.gameVersion,
    this.chat,
    this.sections = const {},
  });

  /// The blocks of state beyond the fields of this message, by name, see
  /// `StateSections`; empty for servers which do not send any.
  final Map<String, Object?> sections;

  /// The chat of the session, see `ChatMessage.toJson`; `null` for servers
  /// which do not send it.
  final List<Object?>? chat;

  /// The version of the running game, `null` while it is not running - and for
  /// servers which do not send it.
  final String? gameVersion;

  /// The status of the Elite Dangerous servers as the E.D.N.A. server knows
  /// it, see `ServerStatus.toJson`; `null` if not known - and for servers which
  /// do not send it.
  final Map<String, Object?>? edServer;

  /// The commander, see `Commander.toJson`; `null` if not known - and for
  /// servers which do not send it.
  final Map<String, Object?>? cmdr;

  /// The wing the player is in, see `Wing.toJson`; `null` if in none - and for
  /// servers which do not send it.
  final Map<String, Object?>? wing;

  /// Where the player is and has been, see `GalaxyMap.toJson`; `null` if not
  /// known - and for servers which do not send it.
  final Map<String, Object?>? galaxy;

  /// The hold of the ship and what its cargo fetches nearby, see
  /// `CargoHold.toJson`; `null` if not known - and for servers which do not
  /// send it.
  final Map<String, Object?>? cargo;

  /// The colours of the HUD: the matrix of the game and the scheme the
  /// player chose, see `HudColors.toJson`;
  /// `null` for the default HUD - and for servers which do not send it.
  final Map<String, Object?>? hud;

  /// The system the player is in with its bodies, see `SystemMap.toJson`;
  /// `null` if not known - and for servers which do not send it.
  final Map<String, Object?>? system;

  /// Whether the server is still catching up with the journal.
  final bool loading;

  /// Whether a game session is running, as the server judges it.
  final bool running;

  /// The state of the ship, see [Status].
  final Status status;

  /// The latest document per journal event type, keyed by that type.
  final Map<String, Map<String, dynamic>> journal;

  /// This message as a text message for the WebSocket connection.
  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: Protocol.gameStateType,
    Protocol.loadingField: loading,
    Protocol.runningField: running,
    Protocol.statusField: <String, Object?>{
      Protocol.onlineField: status.online,
      Protocol.flagsField: status.flags,
      Protocol.flags2Field: status.flags2,
      Protocol.guiFocusField: status.guiFocusValue,
      if (status.extra.isNotEmpty) Protocol.statusExtraField: status.extra,
    },
    Protocol.journalField: journal,
    if (system != null) Protocol.systemField: system,
    if (hud != null) Protocol.hudField: hud,
    if (galaxy != null) Protocol.galaxyField: galaxy,
    if (cargo != null) Protocol.cargoField: cargo,
    if (cmdr != null) Protocol.cmdrField: cmdr,
    if (wing != null) Protocol.wingField: wing,
    if (edServer != null) Protocol.edServerField: edServer,
    if (gameVersion != null) 'gameVersion': gameVersion,
    if (chat != null && chat!.isNotEmpty) 'chat': chat,
    if (sections.isNotEmpty) Protocol.sectionsField: sections,
  });

  /// Decodes [text], `null` if it is not a game state - which includes journal
  /// events, the messages of other types and states which are incomplete.
  static GameStateMessage? tryDecode(final String text) {
    final decoded = _jsonObject(text);
    if (decoded == null ||
        decoded[Protocol.typeField] != Protocol.gameStateType) {
      return null;
    }
    final loading = decoded[Protocol.loadingField];
    final running = decoded[Protocol.runningField];
    final statusFields = decoded[Protocol.statusField];
    final journalFields = decoded[Protocol.journalField];
    if (loading is! bool ||
        running is! bool ||
        statusFields is! Map<String, Object?> ||
        journalFields is! Map<String, Object?>) {
      return null;
    }
    final online = statusFields[Protocol.onlineField];
    final flags = statusFields[Protocol.flagsField];
    // Older servers do not send the second set of flags, see `Status.flags2`.
    final flags2 = statusFields[Protocol.flags2Field] ?? 0;
    final guiFocus = statusFields[Protocol.guiFocusField];
    if (online is! bool ||
        flags is! int ||
        flags2 is! int ||
        guiFocus is! int) {
      return null;
    }
    final journal = <String, Map<String, dynamic>>{
      for (final entry in journalFields.entries)
        if (entry.value is Map<String, dynamic>)
          entry.key: entry.value! as Map<String, dynamic>,
    };
    return GameStateMessage(
      loading: loading,
      running: running,
      status: Status.fromServer(
        online: online,
        flags: flags,
        flags2: flags2,
        guiFocus: guiFocus,
        // Older servers send none.
        extra: statusFields[Protocol.statusExtraField] is Map<String, Object?>
            ? statusFields[Protocol.statusExtraField]! as Map<String, Object?>
            : const {},
      ),
      journal: journal,
      chat: decoded['chat'] is List ? decoded['chat']! as List<Object?> : null,
      gameVersion: decoded['gameVersion'] is String
          ? decoded['gameVersion']! as String
          : null,
      edServer: decoded[Protocol.edServerField] is Map<String, Object?>
          ? decoded[Protocol.edServerField]! as Map<String, Object?>
          : null,
      wing: decoded[Protocol.wingField] is Map<String, Object?>
          ? decoded[Protocol.wingField]! as Map<String, Object?>
          : null,
      galaxy: decoded[Protocol.galaxyField] is Map<String, Object?>
          ? decoded[Protocol.galaxyField]! as Map<String, Object?>
          : null,
      cargo: decoded[Protocol.cargoField] is Map<String, Object?>
          ? decoded[Protocol.cargoField]! as Map<String, Object?>
          : null,
      cmdr: decoded[Protocol.cmdrField] is Map<String, Object?>
          ? decoded[Protocol.cmdrField]! as Map<String, Object?>
          : null,
      hud: decoded[Protocol.hudField] is Map<String, Object?>
          ? decoded[Protocol.hudField]! as Map<String, Object?>
          : null,
      system: decoded[Protocol.systemField] is Map<String, Object?>
          ? decoded[Protocol.systemField]! as Map<String, Object?>
          : null,
      sections: decoded[Protocol.sectionsField] is Map<String, Object?>
          ? decoded[Protocol.sectionsField]! as Map<String, Object?>
          : const {},
    );
  }

  @override
  String toString() =>
      'GameStateMessage(${running ? 'running' : 'not running'}, '
      '${status.online ? 'online' : 'offline'}, ${journal.keys.join(', ')})';
}

/// How far the Frontier login of an E.D.N.A. server has come.
enum FrontierAuthStatus {
  /// No player is logged in.
  loggedOut,

  /// The server waits for a player to open [AuthStateMessage.loginUrl] and
  /// finish the login there.
  awaitingLogin,

  /// [AuthStateMessage.user] is logged in at Frontier.
  loggedIn,

  /// The last attempt failed, [AuthStateMessage.message] says why.
  failed,
}

/// The Frontier login state an E.D.N.A. server broadcasts to its clients.
///
/// This is what a client instance shows: the state of the login lives on the
/// server alone, see [AuthRequestMessage].
final class AuthStateMessage {
  const AuthStateMessage(this.status, {this.loginUrl, this.user, this.message});

  /// How far the login has come.
  final FrontierAuthStatus status;

  /// The address the player has to open to log in, set while [status] is
  /// [FrontierAuthStatus.awaitingLogin].
  final String? loginUrl;

  /// The name Frontier knows the logged in player by, set while [status] is
  /// [FrontierAuthStatus.loggedIn]. Only that name is broadcast, not the
  /// address or the account details Frontier also sends.
  final String? user;

  /// Why the login failed, set while [status] is [FrontierAuthStatus.failed].
  final String? message;

  /// This message as a text message for the WebSocket connection. Fields which
  /// do not belong to [status] are left out.
  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: Protocol.authStateType,
    Protocol.statusField: status.name,
    if (loginUrl != null) Protocol.loginUrlField: loginUrl,
    if (user != null) Protocol.userField: user,
    if (message != null) Protocol.messageField: message,
  });

  /// Decodes [text], `null` if it is not a login state - which includes player
  /// journal events, requests of clients and states of newer versions of
  /// E.D.N.A.
  static AuthStateMessage? tryDecode(final String text) {
    final decoded = _jsonObject(text);
    if (decoded == null ||
        decoded[Protocol.typeField] != Protocol.authStateType) {
      return null;
    }
    final status = FrontierAuthStatus.values
        .asNameMap()[decoded[Protocol.statusField]];
    if (status == null) {
      return null;
    }
    return AuthStateMessage(
      status,
      loginUrl: decoded[Protocol.loginUrlField] as String?,
      user: decoded[Protocol.userField] as String?,
      message: decoded[Protocol.messageField] as String?,
    );
  }

  @override
  bool operator ==(final Object other) =>
      other is AuthStateMessage &&
      other.status == status &&
      other.loginUrl == loginUrl &&
      other.user == user &&
      other.message == message;

  @override
  int get hashCode => Object.hash(status, loginUrl, user, message);

  @override
  String toString() =>
      'AuthStateMessage(${status.name}${user == null ? '' : ', $user'})';
}

/// A client asking its server to plot, forget or copy a route, see
/// `PlannerOp`. The plan lives on the server.
final class PlannerRequestMessage {
  const PlannerRequestMessage(this.op, [this.params = const {}]);

  final PlannerOp op;
  final Map<String, Object?> params;

  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: 'planner',
    'op': op.name,
    'params': params,
  });

  static PlannerRequestMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null || decoded[Protocol.typeField] != 'planner') {
      return null;
    }
    final op = PlannerOp.values.asNameMap()[decoded['op']];
    final params = decoded['params'];
    if (op == null || params is! Map<String, Object?>) return null;
    return PlannerRequestMessage(op, params);
  }
}

/// A client asking its server to add or remove a bookmark, see `BookmarkOp`.
final class BookmarkRequestMessage {
  const BookmarkRequestMessage(this.op, [this.params = const {}]);

  final BookmarkOp op;
  final Map<String, Object?> params;

  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: 'bookmark',
    'op': op.name,
    'params': params,
  });

  static BookmarkRequestMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null || decoded[Protocol.typeField] != 'bookmark') {
      return null;
    }
    final op = BookmarkOp.values.asNameMap()[decoded['op']];
    final params = decoded['params'];
    if (op == null || params is! Map<String, Object?>) return null;
    return BookmarkRequestMessage(op, params);
  }
}

/// A client asking its server to clear hostile commanders, see `HostileOp`.
final class HostileRequestMessage {
  const HostileRequestMessage(this.op, [this.params = const {}]);

  final HostileOp op;
  final Map<String, Object?> params;

  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: 'hostile',
    'op': op.name,
    'params': params,
  });

  static HostileRequestMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null || decoded[Protocol.typeField] != 'hostile') {
      return null;
    }
    final op = HostileOp.values.asNameMap()[decoded['op']];
    final params = decoded['params'];
    if (op == null || params is! Map<String, Object?>) return null;
    return HostileRequestMessage(op, params);
  }
}

/// A client asking its server about the colonisation state, see
/// `ColonisationOp`.
final class ColonisationRequestMessage {
  const ColonisationRequestMessage(this.op, [this.params = const {}]);

  final ColonisationOp op;
  final Map<String, Object?> params;

  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: 'colonisation',
    'op': op.name,
    'params': params,
  });

  static ColonisationRequestMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null || decoded[Protocol.typeField] != 'colonisation') {
      return null;
    }
    final op = ColonisationOp.values.asNameMap()[decoded['op']];
    final params = decoded['params'];
    if (op == null || params is! Map<String, Object?>) return null;
    return ColonisationRequestMessage(op, params);
  }
}

/// What a client asks its server to fetch for it: clients
/// never talk to anybody but their server, see `ExternalAccess`.
enum DataKind {
  /// Articles of Galnet, params `locale`, `offset`, `limit`.
  galnet,

  /// Systems at EDSM by the start of a name, param `prefix`.
  edsmSearch,

  /// What EDSM knows about one system, param `name`.
  edsmSystem,

  /// The system map for a Galaxy Map selection, params `name` and optional
  /// decimal `address`. The server shares its EDSM cache with Explore.
  edsmBodies,

  /// The ranks of a commander at EDSM, param `name`.
  edsmCommander,

  /// Where a commander was last seen, as far as they share it at EDSM, param
  /// `name`. Servers which do not know it answer with an error.
  edsmCommanderPosition,

  /// What Inara shows of a commander, param `name`: the answer is an
  /// `InaraCommander` as JSON, or `null` if Inara knows none of that name.
  inaraCommander,

  /// Places for bounty hunting at I.N.T.R.A.: the params are the request
  /// object of its API, see `IntraQuery.toJson`.
  intraSearch,

  /// Stations at Spansh: the params are the request object of its
  /// `/api/stations/search` (`filters`, `sort`, `size`, `page`,
  /// `reference_system`); the answer is Spansh's.
  spanshStations,

  /// Systems at Spansh: like [spanshStations], for `/api/systems/search`.
  spanshSystems,

  /// A route plotted at Spansh, params `route` (`neutron`, `galaxy` or
  /// `carrier`) and `form` (the form fields of that plotter, text to text).
  /// The server starts the job and waits for it; the answer is its `result`.
  spanshRoute,

  /// A thumbnail of a photo of the game, params `file` (a name in the
  /// pictures directory of the server) and `width`; the answer is
  /// `{'png': base64}`.
  screenshot,

  /// Remove one confirmed gallery entry on the paired server. The name,
  /// modification timestamp and size must match its current inventory.
  deleteScreenshot,

  /// Elite Dangerous news of Frontier, params `language`, `country`, `feed`
  /// (`news`: announcements and dev logs, `updates`: the update notes),
  /// `offset`, `limit`; the answer is Frontier's.
  frontierNews,

  /// The colonisation project at Raven Colonial for a construction site,
  /// params `systemAddress` and `marketId`. With `linkOnly: true`, returns
  /// just the project ID. Older clients receive their project view fields.
  /// Returns `null` if no project is tracked there.
  ravenProject,

  /// Raven's published construction type identifiers and names.
  ravenBuildTypes,

  /// Registration choices for a locally tracked construction depot.
  ravenRegistration,

  /// Register one tracked construction depot after confirmation.
  ravenRegister,

  /// When the system `systemAddress` ticked last and is expected to tick
  /// next, as EDCAS tells (see `edcasTickFields`); `null` if it knows too
  /// little. Servers answer with an error while the player has not allowed
  /// asking EDCAS.
  edcasTick,

  /// What EDAstro knows about the system `systemAddress` (see
  /// `EdastroSystem`): its Galactic Exploration Catalog entry, or the
  /// nearest one to optional `x`, `y`, `z`, and the codex entries and
  /// organisms reported there. Servers answer with an error while the player
  /// switched EDAstro off.
  edastroSystem,

  /// The log of the server itself, params `stream` (a `LogStream` name),
  /// `search`, `limit` and `ascending`; the answer is a list of entries, see
  /// `LogEntry.toJson`. Never cached, never fetched from the internet.
  logs,

  /// Positions in the server's galaxy.db. A list of Morton cell IDs, a
  /// system name, the nearest system to XYZ, the distant overview, or its
  /// exact coordinate bounds.
  galaxyStars,

  /// Stored body measurements and progress of the active commander.
  systemScans,

  /// Refresh the active commander's Carrier from Frontier on explicit request.
  carrierRefresh,

  /// The server's rate limit and availability, with no Frontier request.
  carrierRefreshStatus,

  /// A filtered page of the active commander's carrier journal history.
  carrierHistory;

  /// Registration may require several rate-limited lookups before one write.
  Duration get requestTimeout => switch (this) {
    ravenRegistration || ravenRegister => const Duration(seconds: 90),
    _ => const Duration(seconds: 30),
  };
}

/// A client asking its server for data of [kind], answered by the
/// [DataResultMessage] with the same [id].
final class DataRequestMessage {
  const DataRequestMessage(this.id, this.kind, this.params);

  final String id;
  final DataKind kind;
  final Map<String, Object?> params;

  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: 'dataRequest',
    'id': id,
    'kind': kind.name,
    'params': params,
  });

  static DataRequestMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null || decoded[Protocol.typeField] != 'dataRequest') {
      return null;
    }
    final id = decoded['id'];
    final kind = DataKind.values.asNameMap()[decoded['kind']];
    final params = decoded['params'];
    if (id is! String || kind == null || params is! Map<String, Object?>) {
      return null;
    }
    return DataRequestMessage(id, kind, params);
  }
}

/// The answer of a server to a [DataRequestMessage]: [data] (JSON) if it got
/// some, [error] if it could not.
final class DataResultMessage {
  const DataResultMessage(this.id, {this.data, this.error});

  final String id;
  final Object? data;
  final String? error;

  String encode() => jsonEncode(<String, Object?>{
    Protocol.typeField: 'dataResult',
    'id': id,
    if (error != null) 'error': error else 'data': data,
  });

  static DataResultMessage? tryDecode(final String message) {
    final decoded = _jsonObject(message);
    if (decoded == null || decoded[Protocol.typeField] != 'dataResult') {
      return null;
    }
    final id = decoded['id'];
    if (id is! String) {
      return null;
    }
    final error = decoded['error'];
    return DataResultMessage(
      id,
      data: decoded['data'],
      error: error is String ? error : null,
    );
  }
}

/// Systems, visits or body scans changed in a committed write on the server.
final class GalaxyCellsMessage {
  const GalaxyCellsMessage(
    this.cells, {
    this.visitsChanged = false,
    this.scans = const {},
  });

  final Set<int> cells;
  final bool visitsChanged;
  final Set<int> scans;

  String encode() => jsonEncode({
    Protocol.typeField: 'galaxyCells',
    'cells': cells.toList(),
    if (visitsChanged) 'visitsChanged': true,
    if (scans.isNotEmpty)
      'scans': [for (final address in scans) address.toString()],
  });

  static GalaxyCellsMessage? tryDecode(final String message) {
    final json = _jsonObject(message);
    if (json?[Protocol.typeField] != 'galaxyCells') return null;
    final cells = json?['cells'];
    if (cells is! List ||
        cells.any((id) => id is! int || id < 0 || id > 0xffffffff)) {
      return null;
    }
    final scans = json?['scans'];
    if (scans != null && scans is! List) return null;
    return GalaxyCellsMessage(
      Set.of(cells.cast<int>()),
      visitsChanged: json?['visitsChanged'] == true,
      scans: {
        if (scans is List)
          for (final address in scans.whereType<String>())
            ?int.tryParse(address),
      },
    );
  }
}
