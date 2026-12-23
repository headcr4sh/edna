import 'package:edna/mining/res_sightings.dart' show ResSighting;
import 'package:flutter/foundation.dart' show Listenable;

/// Browsers always receive these records over their server connection.
Future<Object?> readGalaxyStars(final Map<String, Object?> params) =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<Object?> readSystemScans(String name, int address) =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<List<ResSighting>> readResSightings() =>
    throw UnsupportedError('Only the server reads galaxy.db');

Listenable get resSightingChanges =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<bool> editStation(int market, String? name) =>
    throw UnsupportedError('Only the server edits galaxy.db');
