import 'dart:convert' show jsonDecode;
import 'dart:math' show sqrt;

import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:flutter/services.dart' show rootBundle;

/// The RES Distances Calculator of CMDR VicTic: systems with Resource
/// Extraction Sites, entered by hand. See `doc/edtools.md`.
const edtoolsResPage = 'https://edtools.cc/res.php';

/// Its data, offered "for your own use as a JSON file" on its About page:
/// <https://edtools.cc/res.json>. It no longer changes, so E.D.N.A. bundles
/// it as it is and never downloads it.
const edtoolsResAsset = 'assets/mining/res.json';

/// When the bundled file was changed last, as edtools.cc told
/// (`Last-Modified`).
final edtoolsResDate = DateTime.utc(2023, 9, 5);

/// The kinds of RES, by their field in [edtoolsResAsset].
enum ResKind {
  hazardous('haz'),
  high('high'),
  medium('reg'),
  low('low');

  const ResKind(this.field);

  final String field;

  String get label => switch (this) {
    hazardous => tr('Hazardous RES'),
    high => tr('High RES'),
    medium => tr('Medium RES'),
    low => tr('Low RES'),
  };
}

/// One system of the list: where its RES are, as entered - or as the
/// journal told, see `withSightings`.
final class ResSystem {
  const ResSystem({
    required this.name,
    required this.x,
    required this.y,
    required this.z,
    this.sites = const {},
    this.notes,
    this.fromJournal = false,
  });

  final String name;
  final double x, y, z;

  /// The bodies whose rings hold a RES of each kind, as entered (`3`, `A1`,
  /// once in a while words), each with its distance from the arrival star
  /// in ls if the list has it. From the journal: the rings the player
  /// dropped into, none while the signal is all it told.
  final Map<ResKind, List<(String body, int? ls)>> sites;

  /// What the author of the list noted: stations, repair and rearm, the
  /// faction.
  final String? notes;

  /// Whether [sites] are what the journal told, not what the list has.
  final bool fromJournal;

  double distanceTo(final GalaxySystem s) {
    final (dx, dy, dz) = (x - s.x, y - s.y, z - s.z);
    return sqrt(dx * dx + dy * dy + dz * dz);
  }

  static double? _double(final Object? v) =>
      v is num ? v.toDouble() : double.tryParse('$v');

  /// One entry of the list, `null` if it lacks a place or any RES.
  static ResSystem? tryFromJson(final String name, final Object? j) {
    if (j is! Map) return null;
    final (x, y, z) = (_double(j['x']), _double(j['y']), _double(j['z']));
    if (x == null || y == null || z == null) return null;
    final dist = j['dist_ls'];
    final sites = {
      for (final kind in ResKind.values)
        if ([
              for (final body in '${j[kind.field] ?? ''}'.split(','))
                if (body.trim().isNotEmpty)
                  (
                    body.trim(),
                    dist is Map && dist[body.trim()] is num
                        ? (dist[body.trim()] as num).toInt()
                        : null,
                  ),
            ]
            case final bodies when bodies.isNotEmpty)
          kind: bodies,
    };
    if (sites.isEmpty) return null;
    final notes = '${j['notes'] ?? ''}'.trim();
    return ResSystem(
      name: name,
      x: x,
      y: y,
      z: z,
      sites: sites,
      notes: notes.isEmpty ? null : notes,
    );
  }
}

/// The list of RES systems, as E.D.N.A. keeps it.
final class ResList {
  const ResList({this.systems = const [], this.updated});

  final List<ResSystem> systems;

  /// When the list was changed last.
  final DateTime? updated;

  /// The [count] systems nearest to [here] with a RES of one of [kinds],
  /// nearest first, with their distance in ly.
  List<(ResSystem, double)> nearest(
    final GalaxySystem here, {
    final Set<ResKind> kinds = const {...ResKind.values},
    final int count = 5,
  }) {
    final all = [
      for (final s in systems)
        if (s.sites.keys.any(kinds.contains)) (s, s.distanceTo(here)),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return all.take(count).toList();
  }

  /// The systems of [file], the contents of `res.json`: entries by name.
  static ResList tryFromJson(final Object? file, {final DateTime? updated}) =>
      ResList(
        systems: [
          if (file is Map)
            for (final e in file.entries)
              ?ResSystem.tryFromJson('${e.key}', e.value),
        ],
        updated: updated,
      );
}

Future<ResList>? _bundled;

/// The RES systems of edtools.cc, as bundled with E.D.N.A.: read once.
Future<ResList> loadResList() => _bundled ??= rootBundle
    .loadString(edtoolsResAsset)
    .then(
      (text) => ResList.tryFromJson(jsonDecode(text), updated: edtoolsResDate),
    );
