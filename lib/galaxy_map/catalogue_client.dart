import 'dart:async';
import 'dart:io' show HttpClient;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart' show IOClient;

/// One Spansh GET at a time. Keep TLS and socket callbacks off the Flutter
/// isolate. Access checks, retries and rate limiting remain with the caller.
final class CatalogueClient extends http.BaseClient {
  bool _closed = false;
  void Function()? _abort;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final url = request.url;
    if (_closed || request.method != 'GET' || _abort != null) {
      throw http.ClientException('Cannot start catalogue download', url);
    }
    final response = Completer<http.StreamedResponse>();
    final replies = ReceivePort();
    Isolate? worker;
    var stopped = false;
    void stop() {
      if (stopped) return;
      stopped = true;
      _abort = null;
      replies.close();
      worker?.kill(priority: Isolate.immediate);
    }

    final body = StreamController<Uint8List>(onCancel: stop);
    void fail(Object message) {
      if (stopped) return;
      stop();
      final error = http.ClientException(message.toString(), url);
      if (response.isCompleted) {
        body.addError(error);
      } else {
        response.completeError(error);
      }
      body.close();
    }

    _abort = () => fail('Catalogue download cancelled');
    replies.listen((message) {
      switch (message) {
        case (
          SendPort ack,
          int status,
          int? length,
          Map<String, String> headers,
        ):
          // Acknowledge only when the importer actually consumes a block.
          final stream = body.stream.map((bytes) {
            ack.send(null);
            return bytes;
          });
          response.complete(
            http.StreamedResponse(
              stream,
              status,
              headers: headers,
              contentLength: length,
              request: request,
            ),
          );
        case Uint8List bytes:
          body.add(bytes);
        case null when response.isCompleted:
          stop();
          body.close();
        case String error:
          fail(error);
        default:
          fail(
            message is List
                ? message.first.toString()
                : 'Catalogue download stopped',
          );
      }
    });
    Isolate.spawn(
      _receive,
      (replies.sendPort, url, Map.of(request.headers)),
      onError: replies.sendPort,
      onExit: replies.sendPort,
      debugName: 'Spansh download',
    ).then((isolate) {
      if (stopped) {
        isolate.kill(priority: Isolate.immediate);
      } else {
        worker = isolate;
      }
    }, onError: fail);
    return response.future;
  }

  @override
  void close() {
    _closed = true;
    _abort?.call();
  }
}

Future<void> _receive((SendPort, Uri, Map<String, String>) args) async {
  final (parent, url, headers) = args;
  final client = IOClient(
    HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = const Duration(seconds: 30),
  );
  final ack = ReceivePort();
  try {
    final request = http.Request('GET', url)..headers.addAll(headers);
    final response = await client.send(request);
    parent.send((
      ack.sendPort,
      response.statusCode,
      response.contentLength,
      Map.of(response.headers),
    ));

    // At most 1 MiB in transit, plus the block being filled. Waiting here
    // pauses the socket instead of buffering a multi-GB file in the mailbox.
    final consumed = StreamIterator<void>(ack);
    var sent = 0;
    const size = 64 * 1024;
    final block = Uint8List(size);
    Future<void> send(int length) async {
      if (sent++ >= 16) await consumed.moveNext();
      parent.send(length == size ? block : block.sublist(0, length));
    }

    var used = 0;
    try {
      await for (final data in response.stream) {
        var offset = 0;
        while (offset < data.length) {
          final count = (data.length - offset).clamp(0, size - used);
          block.setRange(used, used + count, data, offset);
          offset += count;
          used += count;
          if (used == size) {
            await send(used);
            used = 0;
          }
        }
      }
    } finally {
      // Include the partial block in the next Range offset on disconnect.
      if (used > 0) await send(used);
    }
  } on http.ClientException catch (error) {
    parent.send(error.message);
  } finally {
    ack.close();
    client.close();
  }
}
