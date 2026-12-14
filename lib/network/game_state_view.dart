import 'dart:convert' show jsonDecode;

import 'package:edna/ed_server_status/ed_server_status.dart' show ServerStatus;
import 'package:edna/network/websocket_server.dart' show WebsocketServer;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/session_storage.dart' show SessionStorage;

/// The state of the game as programs on this computer read it, the same for
/// the MCP server (`McpServer`) and the desktop (`DesktopBus`): what
/// `GameStateMessage` carries, as JSON, with the flags of the status named.
/// A client instance knows what its server sent it.
Map<String, Object?> gameStateJson() {
  final state =
      jsonDecode(WebsocketServer().currentGameState().encode())
          as Map<String, Object?>;
  state['status'] = statusJson(PlayerJournal().status);
  return state;
}

/// [status] as JSON: whether the game writes it, the flags set by name, and
/// the values of `Status.json`.
Map<String, Object?> statusJson(final Status status) => {
  'online': status.online,
  'flags': statusFlagNames(status),
  ...status.extra,
};

/// The overview fields of [gameStateJson] (see [gameStateOverview]) without
/// building the rest of it: cheap enough for every change of the status.
Map<String, Object?> gameStateSummary() {
  final session = SessionStorage();
  final running = WebsocketServer.gameRunning;
  final gameVersion = running ? session.gameVersion.value : null;
  final cmdr = session.cmdr;
  final edServer = ServerStatus.instance.toJson();
  return {
    'running': running,
    'loading': session.isLoading,
    'gameVersion': ?gameVersion,
    'status': statusJson(PlayerJournal().status),
    if (cmdr != null) 'cmdr': cmdr.toJson(),
    'edServer': ?edServer,
  };
}

/// The blocks of data [state] holds, by name: the fixed ones and the
/// sections, `null` where nothing is known yet.
Map<String, Object?> gameStateBlocks(final Map<String, Object?> state) => {
  for (final name in const ['system', 'galaxy', 'cargo', 'wing', 'chat'])
    name: state[name],
  ...?(state['sections'] as Map<String, Object?>?),
};

/// The overview of [state]: whether the game runs, the commander, the status
/// of the ship and of the Frontier servers, and which blocks
/// ([gameStateBlocks]) and journal events can be asked for.
Map<String, Object?> gameStateOverview(final Map<String, Object?> state) {
  final journal = state['journal'] as Map<String, Object?>? ?? const {};
  return {
    for (final key in const [
      'running',
      'loading',
      'gameVersion',
      'status',
      'cmdr',
      'edServer',
    ])
      key: ?state[key],
    'data': [
      for (final e in gameStateBlocks(state).entries)
        if (e.value != null) e.key,
    ],
    'journalEvents': journal.keys.toList()..sort(),
  };
}

/// The flags of [status] which are set, by name.
List<String> statusFlagNames(final Status status) => [
  for (final (name, set) in [
    ('docked', status.docked),
    ('landed', status.landed),
    ('landingGearDown', status.landingGearDown),
    ('shieldsUp', status.shieldsUp),
    ('supercruise', status.supercruise),
    ('inHyperspace', status.inHyperspace),
    ('flightAssistOff', status.flightAssistOff),
    ('hardpointsDeployed', status.hardpointsDeployed),
    ('inWing', status.inWing),
    ('lightsOn', status.lightsOn),
    ('cargoScoopDeployed', status.cargoScoopDeployed),
    ('silentRunning', status.silentRunning),
    ('scoopingFuel', status.scoopingFuel),
    ('fsdMassLocked', status.fsdMassLocked),
    ('fsdCharging', status.fsdCharging),
    ('fsdCooldown', status.fsdCooldown),
    ('lowFuel', status.lowFuel),
    ('overHeating', status.overHeating),
    ('inDanger', status.inDanger),
    ('beingInterdicted', status.beingInterdicted),
    ('hudInAnalysisMode', status.hudInAnalysisMode),
    ('inTaxi', status.inTaxi),
    ('inMulticrew', status.inMulticrew),
    ('onFootInStation', status.onFootInStation),
    ('onFootOnPlanet', status.onFootOnPlanet),
    ('lowOxygen', status.lowOxygen),
    ('lowHealth', status.lowHealth),
    ('cold', status.cold),
    ('hot', status.hot),
    ('glideMode', status.glideMode),
  ])
    if (set) name,
];
