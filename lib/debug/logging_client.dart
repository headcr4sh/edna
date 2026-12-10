import 'dart:convert' show utf8;
import 'dart:typed_data' show Uint8List;

import 'package:edna/debug/error_log.dart' show ErrorLog;
import 'package:edna/debug/log_store.dart';
import 'package:edna/network/service_health.dart' show ServiceHealth;
import 'package:http/http.dart' as http;

/// An [http.Client] which logs every request it sends, and the answer, in
/// the stream of the service asked (see [LogStream.ofHost]).
///
/// Secrets - API keys, tokens, authorisation codes, cookies - are replaced
/// by `***` before anything is logged; bodies are cut to [maxBody]. Whether
/// the service answered goes to [ServiceHealth].
class LoggingClient extends http.BaseClient {
  LoggingClient(this._inner, {final LogStore? store})
    : _store = store ?? LogStore.instance;

  final http.Client _inner;
  final LogStore _store;

  /// The most characters of a body logged.
  static const int maxBody = 32 * 1024;

  @override
  Future<http.StreamedResponse> send(final http.BaseRequest request) async {
    final stream = LogStream.ofHost(request.url.host);
    final what = '${request.method} ${redactUrl(request.url)}';
    _store.add(
      stream,
      '→ $what',
      level: LogLevel.debug,
      detail: _describe(request.headers, _requestBody(request)),
    );
    final watch = Stopwatch()..start();
    final http.StreamedResponse response;
    final Uint8List bytes;
    try {
      response = await _inner.send(request);
      bytes = await response.stream.toBytes();
    } on Object catch (error, stack) {
      // Errors may name the address asked, secrets and all.
      final text = redactText('$error');
      ServiceHealth.instance.observe(request.url.host, error: text);
      _store.add(
        stream,
        '✕ $what failed after ${watch.elapsedMilliseconds} ms: $text',
        level: LogLevel.error,
      );
      ErrorLog.instance.record(
        text == '$error' ? error : text,
        stack,
        source: '${stream.label}: ${request.method} ${request.url.host}',
      );
      rethrow;
    }
    final status = response.statusCode;
    ServiceHealth.instance.observe(request.url.host, status: status);
    _store.add(
      stream,
      '← $status $what (${watch.elapsedMilliseconds} ms)',
      level: status >= 500 || status == 429
          ? LogLevel.error
          : status >= 400
          ? LogLevel.warning
          : LogLevel.info,
      detail: _describe(
        response.headers,
        _bodyText(bytes, response.headers['content-type']),
      ),
    );
    return http.StreamedResponse(
      http.ByteStream.fromBytes(bytes),
      status,
      contentLength: bytes.length,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();

  static String _describe(
    final Map<String, String> headers,
    final String body,
  ) {
    final out = StringBuffer();
    headers.forEach((final name, final value) {
      out.writeln('$name: ${_secretHeader(name) ? '***' : value}');
    });
    if (body.isNotEmpty) {
      out
        ..writeln()
        ..write(body);
    }
    return out.toString().trimRight();
  }

  static String _requestBody(final http.BaseRequest request) {
    if (request is http.Request) {
      return _bodyText(request.bodyBytes, request.headers['content-type']);
    }
    if (request is http.MultipartRequest) {
      return '<multipart: ${request.fields.keys.join(', ')}>';
    }
    return '';
  }

  static String _bodyText(final List<int> bytes, final String? contentType) {
    if (bytes.isEmpty) return '';
    final type = (contentType ?? '').toLowerCase();
    final textual =
        type.isEmpty ||
        type.startsWith('text/') ||
        type.contains('json') ||
        type.contains('xml') ||
        type.contains('x-www-form-urlencoded') ||
        type.contains('javascript');
    if (!textual) return '<${bytes.length} bytes of $type>';
    final text = utf8.decode(bytes, allowMalformed: true);
    return LogEntry.cut(redactBody(text), maxBody);
  }

  static bool _secretHeader(final String name) {
    final n = name.toLowerCase();
    return n == 'authorization' ||
        n == 'cookie' ||
        n == 'set-cookie' ||
        n == 'proxy-authorization' ||
        n.contains('api-key') ||
        n.contains('apikey') ||
        n.contains('token');
  }

  /// Names of parameters and fields whose values are never logged.
  static final RegExp _secretName = RegExp(
    r'^(api_?key|key|token|access_token|refresh_token|id_token|code|'
    r'code_verifier|client_secret|password|secret)$',
    caseSensitive: false,
  );

  /// [url] with the values of secret query parameters replaced.
  static String redactUrl(final Uri url) {
    if (!url.hasQuery) return '$url';
    final query = url.query
        .split('&')
        .map((final pair) {
          final eq = pair.indexOf('=');
          if (eq < 0) return pair;
          final name = Uri.decodeQueryComponent(pair.substring(0, eq));
          return _secretName.hasMatch(name)
              ? '${pair.substring(0, eq)}=***'
              : pair;
        })
        .join('&');
    final base = '${url.replace(query: '')}'.replaceFirst(RegExp(r'\?$'), '');
    return '$base?$query';
  }

  /// [text] - an error, say - with the values of secret query parameters of
  /// any address in it replaced.
  static String redactText(final String text) => text.replaceAllMapped(
    RegExp(r'([?&])([^=&\s#?]+)=([^&\s#]*)'),
    (final m) => _secretName.hasMatch(Uri.decodeQueryComponent(m[2]!))
        ? '${m[1]}${m[2]}=***'
        : m[0]!,
  );

  /// [body] - JSON or a form - with the values of secret fields replaced.
  static String redactBody(final String body) {
    // JSON: "APIkey": "…"
    var out = body.replaceAllMapped(
      RegExp(
        r'"(api_?key|access_token|refresh_token|id_token|token|code|'
        r'code_verifier|client_secret|password|secret)"(\s*:\s*)"(?:\\.|[^"\\])*"',
        caseSensitive: false,
      ),
      (final m) => '"${m[1]}"${m[2]}"***"',
    );
    // A form: refresh_token=…&code=…
    if (!out.trimLeft().startsWith('{') && !out.trimLeft().startsWith('[')) {
      out = out.replaceAllMapped(
        RegExp(r'(^|&)([^=&\s]+)=([^&]*)'),
        (final m) => _secretName.hasMatch(Uri.decodeQueryComponent(m[2]!))
            ? '${m[1]}${m[2]}=***'
            : m[0]!,
      );
    }
    return out;
  }
}
