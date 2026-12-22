import 'package:edna/app_settings.dart' show EdnaAppSettings;

/// The queries the player ran in each database, the latest first, kept over
/// a restart.
abstract final class SqlHistory {
  /// How many are kept for a database.
  static const int limit = 50;

  static List<String> of(final String database) =>
      EdnaAppSettings().sqlHistory(database);

  /// Puts [sql] first; the same one before goes.
  static void add(final String database, final String sql) =>
      EdnaAppSettings().setSqlHistory(database, [
        sql,
        ...of(database).where((final s) => s != sql).take(limit - 1),
      ]);

  static void clear(final String database) =>
      EdnaAppSettings().setSqlHistory(database, const []);
}
