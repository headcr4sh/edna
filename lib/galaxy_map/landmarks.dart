import 'dart:convert';

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/system_address.dart';
import 'package:flutter/services.dart';

/// The position is used only to seed a missing system on the server. All
/// renderers use the position and current system name returned by galaxy.db.
typedef Landmark = ({
  GalaxySystem reference,
  String category,
  String title,
  int? gecId,
});

Future<List<Landmark>>? _catalogue;

Future<List<Landmark>> loadLandmarks() => _catalogue ??= _readLandmarks();

Future<List<Landmark>> _readLandmarks() async {
  try {
    final files = await Future.wait([
      for (final name in [
        'ruins',
        'structures',
        'beacons',
        'thargoids',
        'gec',
        'gmp',
      ])
        _readFile(name),
    ]);
    return [for (final file in files) ...file];
  } catch (_) {
    _catalogue = null;
    rethrow;
  }
}

Future<List<Landmark>> _readFile(final String group) async {
  final text = await rootBundle.loadString('assets/galaxy/places/$group.json');
  final data = jsonDecode(text) as List<dynamic>;
  return [
    for (final row in data.cast<List<dynamic>>())
      (
        reference: GalaxySystem(
          addressKey: row[0] as String,
          address: parseSystemAddress(row[0]),
          name: row[1] as String,
          x: (row[2] as num).toDouble(),
          y: (row[3] as num).toDouble(),
          z: (row[4] as num).toDouble(),
        ),
        title: row[5] as String,
        gecId: group == 'gec' ? row[6] as int : null,
        category: switch (group) {
          'gec' => row[7] as String,
          'gmp' => 'nebulae',
          _ => group,
        },
      ),
  ];
}
