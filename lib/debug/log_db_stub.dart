import 'package:edna/debug/log_store.dart' show LogBackend;

/// Browsers keep the log in memory: there is no log database.
Future<LogBackend?> openLogDatabase({final int? maxBytes}) async => null;
