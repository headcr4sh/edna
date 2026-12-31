import 'package:edna/mining/res_sightings.dart' show ResSighting;
import 'package:flutter/foundation.dart' show Listenable;

/// Browsers always receive these records over their server connection.
Future<Object?> readGalaxyStars(final Map<String, Object?> params) =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<Object?> readSystemScans(String name, int address) =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<Object?> readSessionHistory(Map<String, Object?> params) =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<Object?> colonyPlan(int address, Map<String, Object?> params) =>
    throw UnsupportedError('Only the server edits galaxy.db');

Future<List<ResSighting>> readResSightings() =>
    throw UnsupportedError('Only the server reads galaxy.db');

Listenable get resSightingChanges =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<void> detachStations(int address, int bodyId) =>
    throw UnsupportedError('Only the server edits galaxy.db');

Future<bool> editStation(int market, String? name) =>
    throw UnsupportedError('Only the server edits galaxy.db');

Future<bool> editSystemReserves(int address, String? level) =>
    throw UnsupportedError('Only the server edits galaxy.db');

Future<bool> editFacility(int market, Map<String, Object?> fields) =>
    throw UnsupportedError('Only the server edits galaxy.db');
