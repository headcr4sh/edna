import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/protocol.dart' show DataKind;

/// EDCAS - Elite Dangerous Commander Assistant System: a galaxy database
/// built from the journals of commanders and from EDDN, run by the squadron
/// Legion LXVI, <https://edcas.de>. See `doc/edcas.md`.
const edcasSite = 'https://edcas.de';

/// Where its API answers: the same host as the website.
const edcasApiHost = 'edcas.de';

/// The fields of a tick prediction E.D.N.A. shows - and keeps.
const edcasTickFields = [
  'last_tick',
  'next_tick',
  'window_minutes',
  'samples',
  'slots_per_day',
];

/// When EDCAS saw the background simulation of one system tick last, and
/// when it expects the next tick there - its estimate, made from the ticks
/// it detected in the influence readings commanders uploaded.
final class EdcasTick {
  const EdcasTick({
    required this.systemAddress,
    required this.nextTick,
    required this.windowMinutes,
    required this.samples,
    this.lastTick,
    this.slotsPerDay = 1,
  });

  final int systemAddress;

  /// The last tick EDCAS detected: its first reading after the tick.
  final DateTime? lastTick;

  /// The middle of the window the next tick is expected in.
  final DateTime nextTick;

  /// Half the width of that window.
  final int windowMinutes;

  /// How many detected ticks the estimate rests on.
  final int samples;

  /// How many ticks a day EDCAS sees in the system: 1, or 2.
  final int slotsPerDay;

  /// The page of the system at EDCAS.
  Uri get url => Uri.parse('$edcasSite/system/$systemAddress');

  /// EDCAS's answer for [systemAddress], `null` if it is not a prediction -
  /// EDCAS answers `null` while it has seen too few ticks there.
  static EdcasTick? tryFromJson(final int systemAddress, final Object? j) {
    if (j is! Map) return null;
    final next = DateTime.tryParse('${j['next_tick']}');
    final window = j['window_minutes'];
    final samples = j['samples'];
    if (next == null || window is! num || samples is! num) return null;
    final slots = j['slots_per_day'];
    return EdcasTick(
      systemAddress: systemAddress,
      lastTick: DateTime.tryParse('${j['last_tick']}'),
      nextTick: next,
      windowMinutes: window.toInt(),
      samples: samples.toInt(),
      slotsPerDay: slots is num ? slots.toInt() : 1,
    );
  }
}

/// What EDCAS knows about the ticks of the system [systemAddress], `null`
/// if it knows too little. Servers ask EDCAS - if the player allowed it -
/// and clients their server; both keep the answer for a while, see
/// [RemoteData].
Future<EdcasTick?> fetchEdcasTick(
  final int systemAddress, {
  final RemoteData? data,
}) async {
  final answer = await (data ?? RemoteData.instance).get(DataKind.edcasTick, {
    'systemAddress': systemAddress,
  });
  return EdcasTick.tryFromJson(systemAddress, answer);
}
