import 'dart:isolate';

import 'device_lights.dart' show LightException, LightStatus;

/// Owns a HID backend and its native handles on a dedicated isolate. Even
/// nonblocking hidraw descriptors can block in write(2) and feature ioctls.
/// Execute whole transactions in order, never interleaving their reports.
class HidWorker<T extends Object> {
  HidWorker(this._create) : _local = null;
  HidWorker.local(this._local) : _create = null;
  final T Function()? _create;
  final T? _local;
  Future<SendPort>? _commands;

  Future<R> run<R>(Future<R> Function(T) operation) async {
    if (_local case final T backend) return operation(backend);
    final commands = await (_commands ??= _start());
    final reply = ReceivePort();
    try {
      commands.send((reply.sendPort, operation));
      final result = await reply.first;
      if (result is LightException) throw result;
      return result as R;
    } finally {
      reply.close();
    }
  }

  /// Shut down the backend on the isolate that opened it. Closing an unused
  /// backend must not spawn an isolate (in particular on the web).
  Future<void> close(Future<void> Function(T) release) async {
    if (_local case final T backend) return release(backend);
    final commands = _commands;
    if (commands == null) return;
    try {
      final port = await commands;
      try {
        await run(release);
      } finally {
        port.send(null);
      }
    } finally {
      _commands = null;
    }
  }

  Future<SendPort> _start() async {
    final ready = ReceivePort();
    try {
      await Isolate.spawn(_serve<T>, (
        ready.sendPort,
        _create!,
      ), debugName: 'HID $T');
      final result = await ready.first;
      if (result is LightException) throw result;
      return result as SendPort;
    } finally {
      ready.close();
    }
  }
}

Future<void> _serve<T>((SendPort, T Function()) args) async {
  final (ready, create) = args;
  final T backend;
  try {
    backend = create();
  } catch (e) {
    ready.send(_failure(e));
    return;
  }
  final commands = ReceivePort();
  ready.send(commands.sendPort);
  await for (final message in commands) {
    if (message == null) break;
    final (reply, operation) =
        message as (SendPort, Future<Object?> Function(T));
    try {
      reply.send(await operation(backend));
    } catch (e) {
      reply.send(_failure(e));
    }
  }
  commands.close();
}

LightException _failure(Object error) => error is LightException
    ? error
    : LightException(LightStatus.failed, error.toString());
