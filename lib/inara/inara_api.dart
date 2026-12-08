import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' show Client, Response;

import 'inara_cache.dart' show InaraCache;

/// The one address the Inara API is used at, see
/// <https://inara.cz/elite/inara-api-devguide/>.
const String inaraApiUrl = 'https://inara.cz/inapi/v1/';

/// The name Inara knows E.D.N.A. by.
///
/// Inara wants to be told the name an application sends under, so that it can
/// point at it when a key misbehaves, see the developer guide linked above.
const String inaraAppName = 'E.D.N.A.';

/// The version sent along with [inaraAppName], keep it in step with
/// `pubspec.yaml` - Inara refuses applications which look out of date.
const String inaraAppVersion = '1.0.0';

/// One event to ask Inara about or to tell it, [data] being the properties the
/// documentation of that event names.
final class InaraEvent {
  InaraEvent(this.name, this.data, {final DateTime? timestamp})
    : timestamp = (timestamp ?? DateTime.now()).toUtc();

  /// Name of the event, like `getCommanderProfile`.
  final String name;

  /// What the event is asked with or carries, as the documentation of the event
  /// describes it - a map, or a list of them for the events which take several
  /// items at once.
  final Object? data;

  /// When what happened happened; Inara ignores an event which reports an
  /// older state than the one it has.
  final DateTime timestamp;

  Map<String, Object?> toJson() => <String, Object?>{
    'eventName': name,
    // Inara wants ISO 8601 without the fractions of the second.
    'eventTimestamp': '${timestamp.toIso8601String().substring(0, 19)}Z',
    'eventData': data,
  };

  @override
  String toString() => 'InaraEvent($name at $timestamp)';
}

/// What Inara answered for one event.
///
/// A status of 200 is what was asked for, 202 a warning, 204 "no results" and
/// 400 an error of the sender, see
/// <https://inara.cz/elite/inara-api-docs/>.
final class InaraReply {
  const InaraReply(this.status, {this.statusText, this.data});

  final int status;

  /// What Inara says about a warning or an error, `null` otherwise.
  final String? statusText;

  /// What the event brought back, a map or a list of them depending on the
  /// event, `null` when there is nothing.
  final Object? data;

  bool get isOk => status == 200 || status == 202;

  Map<String, Object?> toJson() => <String, Object?>{
    'eventStatus': status,
    if (statusText != null) 'eventStatusText': statusText,
    'eventData': data,
  };

  factory InaraReply.fromJson(final Map<String, Object?> json) => InaraReply(
    json['eventStatus'] as int? ?? 0,
    statusText: json['eventStatusText'] as String?,
    data: json['eventData'],
  );

  @override
  String toString() =>
      'InaraReply($status${statusText == null ? '' : ', '
                '$statusText'})';
}

/// The HTTP client E.D.N.A. asks Inara with.
///
/// Variable so that tests watch what is sent instead of reaching inara.cz, the
/// way `frontierCacheFile` does it for the cache.
Client Function() inaraHttpClient = Client.new;

/// Client of the Inara API: one address, JSON in, JSON out.
///
/// Every request carries the [apiKey] of the player - Inara hands keys out to
/// players on their account page and to applications for read-only questions -
/// and the name of the commander everything is about, which is taken from the
/// journal and not typed in, as Inara asks.
///
/// Inara wants to be asked as rarely as it can stand: everything which is
/// fetched goes through [cache] and what is collected from the journal is sent
/// in batches, see `Inara`.
///
/// ```dart
/// final inara = InaraApi(apiKey: 'fdg58sdf48gf8asd1', cache: InaraCache());
/// final reply = await inara.query('getCommanderProfile', {'searchName': 'Hull Serena'});
/// ```
class InaraApi {
  InaraApi({
    required this.apiKey,
    this.commanderName,
    this.commanderFrontierId,
    this.cache,
    final Client? httpClient,
  }) : _http = httpClient ?? inaraHttpClient();

  /// The key of the player or of this application, empty while none was
  /// configured - which is what keeps every request here.
  final String apiKey;

  /// The commander the events are about, as the journal names them.
  String? commanderName;

  /// The Frontier id of [commanderName], `F123456` in the journal, so that
  /// Inara can tell two commanders of the same name apart.
  String? commanderFrontierId;

  /// Where the answers of the read-only events are kept between runs, `null`
  /// for a client which asks Inara on every request, see [query].
  final InaraCache? cache;

  final Client _http;

  /// Sends [events] as one batch, answering what Inara said about each of them
  /// - an empty list when Inara did not take the batch at all.
  Future<List<InaraReply>> send(final List<InaraEvent> events) async {
    if (events.isEmpty || apiKey.isEmpty || !ExternalAccess.allowed) {
      return const <InaraReply>[];
    }
    try {
      final response = await _http.post(
        Uri.parse(inaraApiUrl),
        headers: const <String, String>{
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'header': _header(),
          'events': events.map((final event) => event.toJson()).toList(),
        }),
      );
      final replies = _repliesOf(response);
      if (replies == null) {
        debugPrint(
          'E.D.N.A. Inara: $inaraApiUrl answered with HTTP '
          '${response.statusCode}, ${events.length} events are dropped.',
        );
        return const <InaraReply>[];
      }
      return replies;
    } on Object catch (error) {
      debugPrint('E.D.N.A. Inara: events cannot be sent: $error');
      return const <InaraReply>[];
    }
  }

  /// What Inara has about [eventName] asked with [data]: straight out of
  /// [cache] as long as an answer of less than `inaraCacheTtl` is kept, from
  /// Inara otherwise, in which case it is stored for the next
  /// `inaraCacheTtl`.
  ///
  /// `null` if Inara says nothing or refuses the question - an answer which
  /// brought nothing is not kept, so that it is asked again on the next
  /// occasion instead of being believed for ten minutes.
  ///
  /// [anonymous] questions carry no commander in the header: Inara then
  /// answers about the account the key belongs to.
  Future<InaraReply?> query(
    final String eventName,
    final Object? data, {
    final bool anonymous = false,
  }) async {
    final key =
        '${anonymous ? 'anonymous:' : ''}$eventName:${jsonEncode(data)}';
    final cached = await cache?.read(key);
    if (cached != null) {
      return InaraReply.fromJson(cached);
    }
    final name = commanderName;
    final id = commanderFrontierId;
    if (anonymous) {
      commanderName = null;
      commanderFrontierId = null;
    }
    final List<InaraReply> replies;
    try {
      replies = await send(<InaraEvent>[InaraEvent(eventName, data)]);
    } finally {
      commanderName = name;
      commanderFrontierId = id;
    }
    final reply = replies.firstOrNull;
    if (reply == null || !reply.isOk) {
      return null;
    }
    await cache?.write(key, reply.toJson());
    return reply;
  }

  void close() => _http.close();

  /// Who asks: the application, the key and the commander everything is about.
  Map<String, Object?> _header() => <String, Object?>{
    'appName': inaraAppName,
    'appVersion': inaraAppVersion,
    // Spelled this way in the documentation of the Inara API.
    'APIkey': apiKey,
    if (commanderName?.isNotEmpty == true) 'commanderName': commanderName,
    if (commanderFrontierId?.isNotEmpty == true)
      'commanderFrontierID': commanderFrontierId,
  };

  /// What [response] says about the events of the batch, `null` if it is
  /// nothing Inara had to say about them.
  static List<InaraReply>? _repliesOf(final Response response) {
    if (response.statusCode != 200) {
      return null;
    }
    final Object? json;
    try {
      json = jsonDecode(response.body);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) {
      return null;
    }
    // A whole batch is refused at once, and only the header says why.
    final header = json['header'];
    if (header is Map<String, Object?> &&
        (header['eventStatus'] as int? ?? 0) >= 400) {
      debugPrint(
        'E.D.N.A. Inara: Inara refused this batch: '
        '${header['eventStatusText'] ?? header['eventStatus']}',
      );
    }
    final answers = json['events'];
    if (answers is! List) {
      return null;
    }
    return answers
        .map(
          (final answer) => answer is Map<String, Object?>
              ? InaraReply.fromJson(answer)
              : const InaraReply(
                  400,
                  statusText: 'Inara answered without an event.',
                ),
        )
        .toList();
  }
}
