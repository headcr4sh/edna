import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/version.dart' show ednaVersion;
import 'package:http/http.dart' as http;

import 'device_lights.dart';
import 'razer_chroma.dart';

/// Razer devices on Windows, through the Chroma SDK which Razer Synapse
/// serves on this computer (see doc/razer-chroma.md): E.D.N.A. opens a
/// session, keeps it with a heartbeat and closes it when done, which gives
/// the devices their own lighting back.
///
/// The SDK lights all devices of a kind at once ([RazerKind]) and tells
/// neither which devices there are nor which kinds are connected: all kinds
/// are offered. It has no breathing of two colours, so E.D.N.A. lets the
/// devices breathe itself.
class RazerChromaSdk implements LightBackend<RazerDevice> {
  RazerChromaSdk({
    final http.Client? client,
    this.heartbeat = const Duration(seconds: 1),
    this.settle = const Duration(seconds: 1),
    this.timeout = const Duration(seconds: 3),
  }) : _client = client ?? http.Client();

  /// Where Synapse answers: on this computer alone.
  static final url = Uri.parse('http://localhost:54235/razer/chromasdk');

  /// What Synapse is told of E.D.N.A., and shows in its list of apps.
  static Map<String, Object> get application => {
    'title': 'E.D.N.A.',
    'description': 'Elite Dangerous Navigation Assistant $ednaVersion',
    'author': {
      'name': 'E.D.N.A.',
      'contact': 'https://github.com/headcr4sh/edna',
    },
    'device_supported': [for (final kind in RazerKind.values) kind.name],
    'category': 'application',
  };

  final http.Client _client;

  /// How often the session is said to be in use: Synapse closes one after
  /// 15 seconds without; the SDK asks for every second.
  final Duration heartbeat;

  /// How long a new session needs before it takes effects.
  final Duration settle;

  /// How long to wait for an answer of Synapse.
  final Duration timeout;

  Uri? _session;
  Timer? _heartbeatTimer;

  static const _json = {'Content-Type': 'application/json'};

  /// The lighting before cannot be read back: the device keeps the HUD
  /// colour, or Synapse lights the kind again when the session ends.
  @override
  Future<void> release(final RazerDevice device) async {}

  @override
  bool get breathes => false;

  @override
  bool get restoresOnClose => true;

  /// All kinds, once a session is open; `null` while Synapse does not answer.
  @override
  Future<List<RazerDevice>?> devices() async {
    if (_session == null) {
      try {
        final response = await _client
            .post(url, headers: _json, body: jsonEncode(application))
            .timeout(timeout);
        final uri = (jsonDecode(response.body) as Map)['uri'];
        if (uri is! String) return null;
        _session = Uri.parse(uri);
      } on Exception {
        return null;
      }
      _heartbeatTimer = Timer.periodic(heartbeat, (_) => unawaited(_beat()));
      await Future<void>.delayed(settle);
    }
    return [for (final kind in RazerKind.values) RazerDevice.ofKind(kind)];
  }

  Future<void> _beat() async {
    final session = _session;
    if (session == null) return;
    try {
      await _client.put(_at(session, 'heartbeat')).timeout(timeout);
    } on Exception {
      // Synapse is gone, or restarted: a new session at the next scan.
      if (identical(session, _session)) _drop();
    }
  }

  /// Lights all devices of the kind. A kind of which none is connected says
  /// so in its answer, which is all right.
  @override
  Future<void> light(final RazerDevice device, final DeviceLight light) async {
    final session = _session;
    if (session == null) throw const LightException(LightStatus.noDriver);
    final c = light.colour;
    // Blue, green, red: the SDK's order.
    final bgr = (c & 0xff) << 16 | (c >> 8 & 0xff) << 8 | (c >> 16 & 0xff);
    try {
      await _client
          .put(
            _at(session, device.id),
            headers: _json,
            body: jsonEncode({
              'effect': 'CHROMA_STATIC',
              'param': {'color': bgr},
            }),
          )
          .timeout(timeout);
    } on Exception catch (e) {
      if (identical(session, _session)) _drop();
      throw LightException(LightStatus.failed, '$e');
    }
  }

  @override
  Future<void> close() async {
    final session = _session;
    _drop();
    if (session == null) return;
    try {
      await _client.delete(session).timeout(timeout);
    } on Exception {
      // Gone already: Synapse ends the session by itself.
    }
  }

  void _drop() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _session = null;
  }

  static Uri _at(final Uri session, final String path) =>
      session.replace(path: '${session.path}/$path');
}
