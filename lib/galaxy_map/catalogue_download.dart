part of 'star_catalogue.dart';

// Downloads come from a static file host, independently of Spansh API jobs.
final _downloadLimiter = RateLimiter(
  'Spansh downloads',
  minGap: const Duration(seconds: 1),
);

final class _DumpChanged implements Exception {}

/// Keep the same gzip decoder alive over short network interruptions. Never
/// concatenate bytes from two nightly files, even if they have the same size.
class _Download {
  _Download(this.client, this.url, this.limiter, this.cancelled);

  final http.Client client;
  final Uri url;
  final RateLimiter limiter;
  final bool Function() cancelled;
  static const _timeout = Duration(minutes: 1);
  late final DateTime modified;

  Future<http.StreamedResponse> _get(Map<String, String> headers) async {
    await limiter.acquire();
    if (cancelled()) throw http.ClientException('Download cancelled');
    ExternalAccess.check(url);
    final request = http.Request('GET', url)
      ..headers.addAll({
        'User-Agent': ednaUserAgent,
        'Accept-Encoding': 'identity',
        ...headers,
      });
    final log = LogStore.instance;
    log.add(LogStream.spansh, '→ GET $url');
    final response = await client.send(request).timeout(_timeout);
    final status = response.statusCode;
    if (!limiter.observe(status, response.headers) && status >= 500) {
      limiter.failed(retryAfter: retryAfterOf(response.headers['retry-after']));
    }
    log.add(
      LogStream.spansh,
      '← $status GET $url',
      level: status >= 400 ? LogLevel.error : LogLevel.info,
    );
    if (status == HttpStatus.requestedRangeNotSatisfiable &&
        headers.containsKey('Range')) {
      throw _DumpChanged();
    }
    if (status != HttpStatus.ok &&
        status != HttpStatus.partialContent &&
        status != HttpStatus.notModified) {
      throw http.ClientException('Spansh answered $status for ${url.path}');
    }
    return response;
  }

  Future<http.StreamedResponse?> open(
    DateTime? since,
    CatalogueResume? resume,
  ) async {
    if (resume != null) {
      modified = resume.modified;
      return _range(resume.point.offset, resume.total, resume.etag);
    }
    final response = await _get({
      if (since != null) 'If-Modified-Since': HttpDate.format(since.toUtc()),
    });
    if (since != null && response.statusCode == HttpStatus.notModified) {
      return null;
    }
    final stamp = response.headers['last-modified'];
    // A closing JSON bracket can arrive even if the transfer has lost
    // the gzip trailer. The static host supplies an exact length.
    if (response.statusCode != HttpStatus.ok ||
        stamp == null ||
        (response.contentLength ?? 0) <= 0) {
      throw const FormatException(
        'Missing Spansh dump size or modification time',
      );
    }
    modified = HttpDate.parse(stamp);
    if (since != null && !modified.isAfter(since)) return null;
    return response;
  }

  Future<http.StreamedResponse> _range(
    int offset,
    int total,
    String? tag,
  ) async {
    final validator = tag != null && !tag.startsWith('W/')
        ? tag
        : HttpDate.format(modified);
    final response = await _get({
      'Range': 'bytes=$offset-',
      'If-Range': validator,
    });
    if (response.statusCode != HttpStatus.partialContent ||
        response.headers['content-range'] !=
            'bytes $offset-${total - 1}/$total' ||
        response.headers['last-modified'] != HttpDate.format(modified) ||
        tag != null && response.headers['etag'] != tag) {
      throw _DumpChanged();
    }
    return response;
  }

  Stream<List<int>> read(
    http.StreamedResponse response,
    int total,
    int offset,
  ) async* {
    final tag = response.headers['etag'];
    for (var attempt = 0; ; attempt++) {
      try {
        await for (final data in response.stream.timeout(_timeout)) {
          if (cancelled()) return;
          offset += data.length;
          yield data;
        }
        if (offset == total) return;
        throw http.ClientException('Incomplete Spansh download');
      } on Object catch (e) {
        if (cancelled()) return;
        if (e is! http.ClientException &&
                e is! TimeoutException &&
                e is! SocketException ||
            attempt >= 2 ||
            offset >= total) {
          rethrow;
        }
      }
      // A transport failure gets at most two range retries, 1s then 2s
      // apart. HTTP errors, including Retry-After, go through the limiter.
      await Future<void>.delayed(limiter.minGap * (1 << attempt));
      if (cancelled()) return;
      response = await _range(offset, total, tag);
    }
  }
}
