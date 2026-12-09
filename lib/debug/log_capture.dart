import 'dart:async' show unawaited;
import 'dart:ui' show PlatformDispatcher;

import 'package:edna/debug/error_log.dart';
import 'package:edna/debug/log_db_stub.dart'
    if (dart.library.io) 'package:edna/debug/log_db_io.dart'
    show openLogDatabase;
import 'package:edna/debug/log_store.dart';
import 'package:flutter/foundation.dart'
    show DebugPrintCallback, FlutterError, debugPrint;
import 'package:logger/logger.dart' show Level, LogEvent, Logger;

bool _installed = false;

/// Collects what E.D.N.A. says - `debugPrint`, the `logger` and every error
/// nobody caught - in the app log (see [LogStore]) and the errors of this
/// run (see [ErrorLog]). See [useLogDatabase] for keeping it.
///
/// Called once, first thing, by `main`; tests leave it out.
void installLogCapture() {
  if (_installed) return;
  _installed = true;
  final store = LogStore.instance;

  final DebugPrintCallback print = debugPrint;
  debugPrint = (final String? message, {final int? wrapWidth}) {
    print(message, wrapWidth: wrapWidth);
    if (message == null || message.isEmpty) return;
    final lower = message.toLowerCase();
    store.add(
      LogStream.app,
      message,
      level:
          lower.contains('error') ||
              lower.contains('failed') ||
              lower.contains('cannot')
          ? LogLevel.warning
          : LogLevel.info,
    );
  };

  Logger.addLogListener((final LogEvent event) {
    final level = event.level.value >= Level.error.value
        ? LogLevel.error
        : event.level.value >= Level.warning.value
        ? LogLevel.warning
        : event.level.value >= Level.info.value
        ? LogLevel.info
        : LogLevel.debug;
    store.add(
      LogStream.app,
      '${event.message}',
      // When it happened, not when it reached the log.
      at: event.time,
      level: level,
      detail: [
        if (event.error != null) '${event.error}',
        if (event.stackTrace != null) '${event.stackTrace}',
      ].join('\n\n'),
    );
    if (level == LogLevel.error) {
      ErrorLog.instance.record(
        (event.error ?? event.message ?? 'Error') as Object,
        event.stackTrace,
        source: 'E.D.N.A.',
      );
    }
  });

  final previousFlutter = FlutterError.onError;
  FlutterError.onError = (final details) {
    _noteError(details.exception, details.stack, details.library ?? 'Flutter');
    previousFlutter?.call(details);
  };

  final dispatcher = PlatformDispatcher.instance;
  final previousPlatform = dispatcher.onError;
  dispatcher.onError = (final error, final stack) {
    _noteError(error, stack, 'E.D.N.A.');
    return previousPlatform?.call(error, stack) ?? false;
  };
}

/// Keeps the log in the log database from now on, with what was logged
/// before, letting it take at most [maxBytes] (see
/// `EdnaAppSettings.logMaxBytes`). Browsers have none: their log stays in
/// memory.
Future<void> useLogDatabase({required final int maxBytes}) async {
  await LogStore.instance.limitTo(maxBytes);
  final backend = await openLogDatabase(maxBytes: maxBytes);
  if (backend != null) unawaited(LogStore.instance.useBackend(backend));
}

void _noteError(
  final Object error,
  final StackTrace? stack,
  final String source,
) {
  ErrorLog.instance.record(error, stack, source: source);
  LogStore.instance.add(
    LogStream.app,
    '$error',
    level: LogLevel.error,
    detail: stack?.toString(),
  );
}
