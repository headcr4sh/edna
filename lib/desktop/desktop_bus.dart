import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show File, Platform;
import 'dart:math' show Random;

import 'package:dbus/dbus.dart';
import 'package:edna/network/game_state_view.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter/foundation.dart';

/// What E.D.N.A. offers the Linux desktop on the session bus: the state of
/// the game, read only, for shell extensions, panels and scripts; see
/// [GameStateObject]. The MCP server (`McpServer`) is for AI assistants and
/// needs a token; this needs none, as the session bus is the player's own.
///
/// Every instance offers what it knows, a client what its server sent it.
/// Only one instance of a session can own [name]: the others go without.
class DesktopBus {
  DesktopBus._();

  static final DesktopBus instance = DesktopBus._();

  /// The bus name. A Flatpak may own the names below its application ID
  /// without asking.
  static const String name = 'com.cathive.edna.GameState';

  static bool get supported => !kIsWeb && Platform.isLinux;

  DBusClient? _client;
  GameStateObject? _object;

  Future<void> start() async {
    if (!supported || _client != null) return;
    final client = DBusClient.session();
    _client = client;
    try {
      final object = GameStateObject();
      await client.registerObject(object);
      final reply = await client.requestName(
        name,
        flags: {DBusRequestNameFlag.doNotQueue},
      );
      if (reply != DBusRequestNameReply.primaryOwner &&
          reply != DBusRequestNameReply.alreadyOwner) {
        debugPrint('E.D.N.A. D-Bus: $name is taken by another instance.');
        await stop();
        return;
      }
      object.watch();
      _object = object;
      debugPrint('E.D.N.A. D-Bus: serving $name');
    } on Exception catch (e) {
      debugPrint('E.D.N.A. D-Bus: no session bus: $e');
      await stop();
    }
  }

  Future<void> stop() async {
    _object?.unwatch();
    _object = null;
    final client = _client;
    _client = null;
    await client?.close();
  }
}

/// The state of the game at [objectPath], interface [interface]:
///
/// Properties, read only, changes signalled with `PropertiesChanged` (at most
/// once a second):
///  * `Running` (b): whether the game runs.
///  * `Commander` (s), `StarSystem` (s), `Body` (s): the commander, the
///    current star system and the body near which the ship is; empty if not
///    known.
///  * `Flags` (as): the flags of `Status.json` which are set, by name, e.g.
///    `docked`, `supercruise`, `lowFuel`.
///  * `State` (s): JSON of whether the game runs and is loading, its
///    version, the status (`Status.json`), the commander and the status of
///    the Frontier servers.
///
/// Methods, which answer JSON or fail with `<interface>.Error.NotKnown`:
///  * `GetData(s name)`: a block of what E.D.N.A. knows, e.g. `system`,
///    `cargo`, `missions`, `ship`; the same blocks as `get_data` of the MCP
///    server.
///  * `GetJournalEvent(s event)`: the latest journal entry of one event type
///    as the game wrote it, e.g. `Location`, `Loadout`, `Rank`.
class GameStateObject extends DBusObject {
  GameStateObject() : super(DBusObjectPath(objectPath));

  static const String objectPath = '/com/cathive/edna/GameState';
  static const String interface = 'com.cathive.edna.GameState1';
  static const String notKnownError = '$interface.Error.NotKnown';

  Map<String, DBusValue> _last = const {};
  Timer? _pending;

  Map<String, DBusValue> _current() => gameStateProperties(
    gameStateSummary(),
    starSystem: SessionStorage().systemMap?.name,
  );

  void watch() {
    _last = _current();
    PlayerJournal().addListener(_changed);
    SessionStorage().addListener(_changed);
  }

  void unwatch() {
    PlayerJournal().removeListener(_changed);
    SessionStorage().removeListener(_changed);
    _pending?.cancel();
    _pending = null;
  }

  /// The status changes many times a second: told at most once a second.
  void _changed() {
    _pending ??= Timer(const Duration(seconds: 1), () {
      _pending = null;
      final now = _current();
      final changed = {
        for (final e in now.entries)
          if (_last[e.key] != e.value) e.key: e.value,
      };
      _last = now;
      if (changed.isNotEmpty) {
        unawaited(emitPropertiesChanged(interface, changedProperties: changed));
      }
    });
  }

  @override
  List<DBusIntrospectInterface> introspect() => [
    DBusIntrospectInterface(
      interface,
      methods: [
        for (final (method, arg) in const [
          ('GetData', 'name'),
          ('GetJournalEvent', 'event'),
        ])
          DBusIntrospectMethod(
            method,
            args: [
              DBusIntrospectArgument(
                DBusSignature('s'),
                DBusArgumentDirection.in_,
                name: arg,
              ),
              DBusIntrospectArgument(
                DBusSignature('s'),
                DBusArgumentDirection.out,
                name: 'json',
              ),
            ],
          ),
      ],
      properties: [
        for (final e in _current().entries)
          DBusIntrospectProperty(
            e.key,
            e.value.signature,
            access: DBusPropertyAccess.read,
          ),
      ],
    ),
  ];

  @override
  Future<DBusMethodResponse> handleMethodCall(
    final DBusMethodCall methodCall,
  ) async {
    if (methodCall.interface != interface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    if (methodCall.signature != DBusSignature('s')) {
      return DBusMethodErrorResponse.invalidArgs();
    }
    final key = methodCall.values.single.asString();
    final state = gameStateJson();
    final Object? value;
    switch (methodCall.name) {
      case 'GetData':
        value = gameStateBlocks(state)[key];
      case 'GetJournalEvent':
        value = (state['journal'] as Map<String, Object?>?)?[key];
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return value == null
        ? DBusMethodErrorResponse(notKnownError, [
            DBusString('Nothing known about $key.'),
          ])
        : DBusMethodSuccessResponse([DBusString(jsonEncode(value))]);
  }

  @override
  Future<DBusMethodResponse> getProperty(
    final String interface,
    final String name,
  ) async {
    final value = interface == GameStateObject.interface
        ? _current()[name]
        : null;
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(final String interface) async =>
      DBusGetAllPropertiesResponse(
        interface == GameStateObject.interface ? _current() : {},
      );

  @override
  Future<DBusMethodResponse> setProperty(
    final String interface,
    final String name,
    final DBusValue value,
  ) async => DBusMethodErrorResponse.propertyReadOnly();
}

/// The properties of [GameStateObject] from [summary] (see
/// `gameStateSummary`) and the name of the current [starSystem].
@visibleForTesting
Map<String, DBusValue> gameStateProperties(
  final Map<String, Object?> summary, {
  final String? starSystem,
}) {
  final status = summary['status'] as Map<String, Object?>? ?? const {};
  final cmdr = summary['cmdr'] as Map<String, Object?>? ?? const {};
  final flags = status['flags'] as List<Object?>? ?? const [];
  return {
    'Running': DBusBoolean(summary['running'] == true),
    'Commander': DBusString(cmdr['name'] as String? ?? ''),
    'StarSystem': DBusString(starSystem ?? ''),
    'Body': DBusString(status['BodyName'] as String? ?? ''),
    'Flags': DBusArray.string(flags.whereType<String>()),
    'State': DBusString(jsonEncode(summary)),
  };
}

/// Whether this is the Flatpak of E.D.N.A.
bool get runsInFlatpak =>
    !kIsWeb && Platform.isLinux && File('/.flatpak-info').existsSync();

const String _portal = 'org.freedesktop.portal.Desktop';

/// Asks the desktop through the Background portal of xdg-desktop-portal
/// whether E.D.N.A. may keep running without a window; the desktop shows the
/// player [reason] and remembers the answer. `false` if not allowed or there
/// is no portal.
Future<bool> requestBackground(final String reason) async {
  final client = DBusClient.session();
  try {
    // Connects. Not `ping`: the bus proxy of Flatpak refuses it.
    await client.nameHasOwner(_portal);
    final token = 'edna${Random().nextInt(1 << 30)}';
    final sender = client.uniqueName.substring(1).replaceAll('.', '_');
    final request = DBusObjectPath(
      '/org/freedesktop/portal/desktop/request/$sender/$token',
    );
    // Listening before asking: an answer the desktop already knows comes at
    // once.
    final response = DBusSignalStream(
      client,
      interface: 'org.freedesktop.portal.Request',
      name: 'Response',
      path: request,
    ).first;
    // Behind the match rule of the stream on the same connection.
    await client.nameHasOwner(_portal);
    await client.callMethod(
      destination: _portal,
      path: DBusObjectPath('/org/freedesktop/portal/desktop'),
      interface: 'org.freedesktop.portal.Background',
      name: 'RequestBackground',
      values: [
        const DBusString(''),
        DBusDict.stringVariant({
          'handle_token': DBusString(token),
          'reason': DBusString(reason),
          'autostart': const DBusBoolean(false),
        }),
      ],
      replySignature: DBusSignature('o'),
    );
    final signal = await response;
    final results = signal.values[1].asStringVariantDict();
    return signal.values[0].asUint32() == 0 &&
        results['background']?.asBoolean() == true;
  } on Exception catch (e) {
    debugPrint('E.D.N.A. background portal: $e');
    return false;
  } finally {
    await client.close();
  }
}
