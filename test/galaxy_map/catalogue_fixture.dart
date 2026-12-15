import 'dart:convert' show jsonEncode, utf8;
import 'dart:io' show File, gzip;

import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/star_catalogue.dart' show StarCatalogue;
import 'package:edna/galaxy_map/visited_systems.dart' show VisitedSystems;

Future<void> importCatalogue(VisitedSystems db, List<GalaxySystem> systems) {
  final rows = systems.map(
    (s) => jsonEncode({
      'id64': s.address,
      'name': s.name,
      'coords': {'x': s.x, 'y': s.y, 'z': s.z},
    }),
  );
  final file = File('${db.databaseFile.path}.gz')
    ..writeAsBytesSync(gzip.encode(utf8.encode('[\n${rows.join(',\n')}\n]')));
  return StarCatalogue(
    systems: db,
  ).importDump(file, dumpOf: DateTime.utc(2026, 12, 11));
}
