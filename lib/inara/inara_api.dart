import 'package:edna/l10n/dates.dart';
import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/version.dart' show ednaVersion;
import 'dart:convert' show jsonDecode, jsonEncode, utf8;

import 'package:crypto/crypto.dart' show sha256;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, visibleForTesting;
import 'package:http/http.dart' show Client, Response;

import 'inara_cache.dart' show InaraCache, inaraCacheTtl;
import 'package:edna/network/rate_limiter.dart';

/// The one address the Inara API is used at, see
/// <https://inara.cz/elite/inara-api-devguide/>.
const String inaraApiUrl = 'https://inara.cz/inapi/v1/';

/// The name Inara knows E.D.N.A. by.
///
/// Inara wants to be told the name an application sends under, so that it can
/// point at it when a key misbehaves, see the developer guide linked above.
const String inaraAppName = 'E.D.N.A.';

/// The version sent along with [inaraAppName]: the one of `pubspec.yaml`,
/// see [ednaVersion] - Inara refuses applications which look out of date.
const String inaraAppVersion = ednaVersion;

/// The key Inara gave E.D.N.A. itself, for read-only questions which need no
/// key of the player; `null` in a build without one (a developer's own),
/// which then takes the one the developer entered in the preferences, see
/// `EdnaAppSettings.inaraGenericApiKey`.
///
/// Baked in by the build pipeline from the `INARA_GENERIC_API_KEY` secret,
/// with `--dart-define=EDNA_INARA_GENERIC_API_KEY=<key>`. It ships with the
/// app and is kept out of the code only so that it can be swapped without a
/// commit. It is never used to write: what is sent about a commander goes
/// with the player's own key, see [InaraApi.readOnly].
String? get inaraBuiltInGenericApiKey =>
    debugInaraBuiltInGenericApiKey ??
    (_inaraBuiltInGenericApiKey.isEmpty ? null : _inaraBuiltInGenericApiKey);

const String _inaraBuiltInGenericApiKey = String.fromEnvironment(
  'EDNA_INARA_GENERIC_API_KEY',
);

/// Stands in for [inaraBuiltInGenericApiKey] in tests, which are built
/// without one.
@visibleForTesting
String? debugInaraBuiltInGenericApiKey;

/// Whether the event [name] only reads: Inara's read events are the `get…`
/// ones, every other one changes something.
bool inaraEventReads(final String name) => name.startsWith('get');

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

/// Keeps E.D.N.A. within what Inara asks of applications - all requests of
/// E.D.N.A. share it: the uploads of the journal, the check of the key and
/// whatever else asks Inara.
///
/// The developer guide of Inara (<https://inara.cz/elite/inara-api-devguide/>)
/// asks applications to "be polite": to batch, to ask as rarely as they can,
/// and - says its author - to send two requests a minute at the most. Keys of
/// applications which push harder are invalidated. So: 30 s apart, and after
/// a failure a pause from 5 minutes up to an hour, see [RateLimiter].
final RateLimiter inaraLimiter = RateLimiter(
  'Inara',
  minGap: const Duration(seconds: 30),
  firstPause: const Duration(minutes: 5),
  maxPause: const Duration(hours: 1),
);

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
    this.isBeingDeveloped = kDebugMode,
    final bool? readOnly,
    final RateLimiter? limiter,
  }) : readOnly =
           readOnly ??
           (apiKey.isNotEmpty &&
               apiKey == EdnaAppSettings().inaraGenericApiKey),
       _http = LoggingClient(httpClient ?? inaraHttpClient()),
       _limiter = limiter ?? inaraLimiter;

  /// What keeps all of E.D.N.A. to two requests a minute at the most and
  /// pauses after failures, see [inaraLimiter].
  final RateLimiter _limiter;

  /// Whether Inara is told that the application is under development, see
  /// the developer guide linked at [inaraApiUrl]: in debug builds always, in
  /// release builds never - the flag is then left out of the header.
  final bool isBeingDeveloped;

  /// The key of the player or of this application, empty while none was
  /// configured - which is what keeps every request here.
  final String apiKey;

  /// Whether only read events go out with [apiKey]: always with
  /// the generic key of the application (`EdnaAppSettings.inaraGenericApiKey`),
  /// which must never write. A batch with anything else
  /// is not sent at all.
  final bool readOnly;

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
  /// - an empty list when Inara did not take the batch at all. [anonymous]
  /// batches carry no commander in the header.
  ///
  /// The header is the one of the moment of the call: the commander may be
  /// another by the time it is the batch's turn.
  Future<List<InaraReply>> send(
    final List<InaraEvent> events, {
    final bool anonymous = false,
  }) async {
    if (events.isEmpty || apiKey.isEmpty || !ExternalAccess.allowed) {
      return const <InaraReply>[];
    }
    if ((!EdnaAppSettings.communityUploads || readOnly) &&
        !events.every((final event) => inaraEventReads(event.name))) {
      debugPrint(
        'E.D.N.A. Inara: a batch which writes is not sent with a read-only '
        'key.',
      );
      return const <InaraReply>[];
    }
    final header = _header(anonymous: anonymous);
    // Two requests a minute at the most, none at all while Inara is given a
    // rest after a failure: Inara asks applications to be polite.
    try {
      await _limiter.acquire();
    } on RateLimited catch (paused) {
      debugPrint(
        'E.D.N.A. Inara: paused until '
        '${formatDateTime(paused.until, seconds: true)} after a failure, '
        '${events.length} events are not sent.',
      );
      return const <InaraReply>[];
    }
    try {
      final response = await _http
          .post(
            Uri.parse(inaraApiUrl),
            headers: const <String, String>{
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'header': header,
              'events': events.map((final event) => event.toJson()).toList(),
            }),
          )
          // A request which hangs would hold up every upload after it.
          .timeout(const Duration(seconds: 30));
      final (replies, refused) = _repliesOf(response);
      if (refused && response.statusCode == 200) {
        _refusedKeys[apiKey] = DateTime.now();
      } else if (replies != null) {
        _refusedKeys.remove(apiKey);
      }
      if (replies == null || refused) {
        _limiter.failed(
          retryAfter: retryAfterOf(response.headers['retry-after']),
        );
        if (replies == null) {
          debugPrint(
            'E.D.N.A. Inara: $inaraApiUrl answered with HTTP '
            '${response.statusCode}, ${events.length} events are dropped.',
          );
        }
        return replies ?? const <InaraReply>[];
      }
      _limiter.succeeded();
      return replies;
    } on Object catch (error) {
      _limiter.failed();
      debugPrint('E.D.N.A. Inara: events cannot be sent: $error');
      return const <InaraReply>[];
    }
  }

  /// What Inara has about [eventName] asked with [data]: straight out of
  /// [cache] as long as an answer of less than `inaraCacheTtl` is kept, from
  /// Inara otherwise, in which case it is stored for the next
  /// `inaraCacheTtl`.
  ///
  /// Every answer Inara gives is kept, a refusal or "no results" as well:
  /// asking again would bring the same. `null` only if Inara did not answer
  /// at all (no connection, a pause, see [inaraLimiter]), which is not kept.
  ///
  /// [anonymous] questions carry no commander in the header: Inara then
  /// answers about the account the key belongs to.
  ///
  /// The same question asked again while it is under way waits for its
  /// answer instead of being sent once more.
  Future<InaraReply?> query(
    final String eventName,
    final Object? data, {
    final bool anonymous = false,
  }) {
    // Under the key it was asked with - by a hash of it: an answer about
    // the commander of one key is never one for another.
    final key =
        '${sha256.convert(utf8.encode(apiKey))}:'
        '${anonymous ? 'anonymous:' : ''}$eventName:${jsonEncode(data)}';
    return _inFlight[key] ??= _query(key, eventName, data, anonymous)
        .whenComplete(() {
          _inFlight.remove(key);
        });
  }

  /// Shared by all clients: the key check and the picture of the player ask
  /// the same question at the start of E.D.N.A.
  static final Map<String, Future<InaraReply?>> _inFlight = {};

  /// The keys Inara refused a batch of, and when.
  static final Map<String, DateTime> _refusedKeys = {};

  /// Whether Inara refused a batch with [apiKey] within `inaraCacheTtl`, and
  /// took none since: the key may be wrong or no longer valid.
  static bool wasRefused(final String apiKey) {
    final at = _refusedKeys[apiKey];
    return at != null && DateTime.now().difference(at) < inaraCacheTtl;
  }

  /// Forgets which keys Inara refused, see [wasRefused].
  static void forgetRefusals() => _refusedKeys.clear();

  Future<InaraReply?> _query(
    final String key,
    final String eventName,
    final Object? data,
    final bool anonymous,
  ) async {
    final cached = await cache?.read(key);
    if (cached != null) {
      return InaraReply.fromJson(cached);
    }
    final replies = await send(<InaraEvent>[
      InaraEvent(eventName, data),
    ], anonymous: anonymous);
    final reply = replies.firstOrNull;
    if (reply != null) await cache?.write(key, reply.toJson());
    return reply;
  }

  void close() => _http.close();

  /// Who asks: the application, the key and the commander everything is about.
  Map<String, Object?> _header({final bool anonymous = false}) =>
      <String, Object?>{
        'appName': inaraAppName,
        'appVersion': inaraAppVersion,
        if (isBeingDeveloped) 'isBeingDeveloped': true,
        // Spelled this way in the documentation of the Inara API.
        'APIkey': apiKey,
        if (!anonymous && commanderName?.isNotEmpty == true)
          'commanderName': commanderName,
        if (!anonymous && commanderFrontierId?.isNotEmpty == true)
          'commanderFrontierID': commanderFrontierId,
      };

  /// What [response] says about the events of the batch - `null` if it is
  /// nothing Inara had to say about them - and whether Inara refused the
  /// batch as a whole, e.g. for an invalid key or too many requests.
  static (List<InaraReply>?, bool) _repliesOf(final Response response) {
    if (response.statusCode != 200) {
      return (null, true);
    }
    final Object? json;
    try {
      json = jsonDecode(response.body);
    } on FormatException {
      return (null, true);
    }
    if (json is! Map<String, Object?>) {
      return (null, true);
    }
    // A whole batch is refused at once, and only the header says why.
    final header = json['header'];
    final refused =
        header is Map<String, Object?> &&
        (header['eventStatus'] as int? ?? 0) >= 400;
    if (refused) {
      debugPrint(
        'E.D.N.A. Inara: Inara refused this batch: '
        '${header['eventStatusText'] ?? header['eventStatus']}',
      );
    }
    final answers = json['events'];
    if (answers is! List) {
      return (null, refused);
    }
    return (
      answers
          .map(
            (final answer) => answer is Map<String, Object?>
                ? InaraReply.fromJson(answer)
                : const InaraReply(
                    400,
                    statusText: 'Inara answered without an event.',
                  ),
          )
          .toList(),
      refused,
    );
  }
}
