import 'dart:developer' as developer;

import 'package:edna/debug/log_store.dart';

/// Logs [message] like `dart:developer`'s `log` - to DevTools while
/// debugging - and in the app log of the debug page as well, also in
/// release builds, where `dart:developer` drops it.
///
/// [level] as `package:logging` has it: 800 info, 900 warning, 1000 severe.
void log(
  final String message, {
  final String name = '',
  final int level = 0,
  final Object? error,
  final StackTrace? stackTrace,
}) {
  developer.log(
    message,
    name: name,
    level: level,
    error: error,
    stackTrace: stackTrace,
  );
  LogStore.instance.add(
    LogStream.app,
    name.isEmpty ? message : '[$name] $message',
    level: level >= 1000
        ? LogLevel.error
        : level >= 900
        ? LogLevel.warning
        : level >= 700 || level == 0
        ? LogLevel.info
        : LogLevel.debug,
    detail: [
      if (error != null) '$error',
      if (stackTrace != null) '$stackTrace',
    ].join('\n\n'),
  );
}
