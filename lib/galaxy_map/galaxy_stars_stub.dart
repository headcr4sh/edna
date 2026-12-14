/// Browsers always receive these records over their server connection.
Future<Object?> readGalaxyStars(final Map<String, Object?> params) =>
    throw UnsupportedError('Only the server reads galaxy.db');

Future<Object?> readSystemScans(String name, int address) =>
    throw UnsupportedError('Only the server reads galaxy.db');
