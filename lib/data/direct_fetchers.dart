import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'dart:async' show TimeoutException;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:ui' show Locale;

import 'package:edna/edsm/edsm_account.dart' show EdsmAccount;
import 'package:edna/intra/intra_model.dart' show intraApiUrl;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/version.dart' show ednaVersion;
import 'package:edna/edsm/edsm_throttle.dart' show EdsmClient;
import 'package:http/http.dart' as http;

const _galnet =
    'https://cms.zaonce.net/{{language}}/jsonapi/node/galnet_article';

/// The Elite Dangerous website in Frontier's CMS, which also has the news of
/// Frontier's other games.
const _eliteSite = '79c77f84-e711-4897-bc3d-008af069ddbd';

/// The game "Elite Dangerous: Odyssey" in Frontier's CMS: its update notes.
const _eliteGame = '59e8f3e9-69a6-4b00-863c-da4bbb3667ac';

/// The address of Frontier's Elite Dangerous news: [feed] `news` for the
/// announcements and dev logs, `updates` for the update notes.
String frontierNewsUrlFor(
  final String language,
  final String? country, {
  final String feed = 'news',
  final int offset = 0,
  final int limit = 12,
}) {
  final updates = feed == 'updates';
  final type = updates ? 'game_update' : 'news_article';
  return 'https://cms.zaonce.net/${_cmsLanguage(language, country)}/jsonapi/'
      'node/$type?sort=-published_at&page[offset]=$offset&page[limit]=$limit'
      '${updates ? '&filter[field_game.id]=$_eliteGame' : '&filter[field_site.id]=$_eliteSite'}'
      '&fields[node--$type]=title,published_at,body,'
      '${updates ? 'field_extended_body,field_patch_notes,field_version' : 'field_category,field_slug'}';
}

/// The Galnet address for [locale].
String galnetUrl(final Locale locale, {int offset = 0, int limit = 12}) =>
    galnetUrlFor(
      locale.languageCode,
      locale.countryCode,
      offset: offset,
      limit: limit,
    );

String galnetUrlFor(
  final String language,
  final String? country, {
  final int offset = 0,
  final int limit = 12,
}) {
  return '${_galnet.replaceFirst('{{language}}', _cmsLanguage(language, country))}'
      '?&sort=-published_at&page[offset]=$offset&page[limit]=$limit';
}

/// The language of Frontier's CMS for [language] and [country], `de-DE`.
String _cmsLanguage(final String language, final String? country) {
  final lang = language.toLowerCase();
  return country != null && country.isNotEmpty
      ? '$lang-${country.toUpperCase()}'
      : switch (lang) {
          'en' => 'en-US',
          'de' => 'de-DE',
          'fr' => 'fr-FR',
          'es' => 'es-ES',
          'ru' => 'ru-RU',
          _ => lang,
        };
}

/// Fetches data from Galnet, EDSM, Spansh and I.N.T.R.A. Only servers do this, see
/// [ExternalAccess]; clients ask their server for it.
class DirectFetchers {
  DirectFetchers({
    final http.Client? client,
    this.edsmHost = 'www.edsm.net',
    this.spanshHost = 'spansh.co.uk',
    this.spanshPollInterval = const Duration(seconds: 2),
    this.spanshJobTimeout = const Duration(minutes: 3),
  }) // EDSM is asked through its throttle, see `EdsmThrottle`.
  : _client = EdsmClient(client),
       _plain = LoggingClient(client ?? http.Client());

  final http.Client _client;

  /// For services which need no throttle.
  final http.Client _plain;
  final String edsmHost;
  final String spanshHost;

  /// How often a Spansh job is asked whether it is done, and how long it is
  /// waited for.
  final Duration spanshPollInterval;
  final Duration spanshJobTimeout;

  /// The plotters of Spansh by the name of a `DataKind.spanshRoute` request.
  static const Map<String, String> _spanshRoutes = {
    'neutron': '/api/route',
    'galaxy': '/api/generic/route',
    'carrier': '/api/fleetcarrier/route',
  };

  Map<String, String> get _headers => {'User-Agent': 'E.D.N.A./$ednaVersion'};

  Future<Object?> fetch(
    final DataKind kind,
    final Map<String, Object?> params,
  ) async {
    ExternalAccess.require(switch (kind) {
      DataKind.galnet => 'Galnet',
      DataKind.frontierNews => 'Frontier news',
      DataKind.intraSearch => 'I.N.T.R.A.',
      DataKind.spanshStations ||
      DataKind.spanshSystems ||
      DataKind.spanshRoute => 'Spansh',
      DataKind.screenshot => 'photos',
      _ => 'EDSM',
    });
    switch (kind) {
      case DataKind.galnet:
        return _get(
          Uri.parse(
            galnetUrlFor(
              '${params['language'] ?? 'en'}',
              params['country'] as String?,
              offset: (params['offset'] as num?)?.toInt() ?? 0,
              limit: (params['limit'] as num?)?.toInt() ?? 12,
            ),
          ),
          const Duration(seconds: 30),
        );
      case DataKind.frontierNews:
        return _get(
          Uri.parse(
            frontierNewsUrlFor(
              '${params['language'] ?? 'en'}',
              params['country'] as String?,
              feed: '${params['feed'] ?? 'news'}',
              offset: (params['offset'] as num?)?.toInt() ?? 0,
              limit: (params['limit'] as num?)?.toInt() ?? 12,
            ),
          ),
          const Duration(seconds: 30),
        );
      case DataKind.edsmSearch:
        return _get(
          Uri.https(edsmHost, '/api-v1/systems', {
            'systemName': '${params['prefix']}',
            'showCoordinates': '1',
          }),
          const Duration(seconds: 15),
        );
      case DataKind.edsmCommander:
        // The key of the player is only sent along about the player
        // themselves, and only once EDSM confirmed it is theirs: it opens
        // profiles which are not public.
        final apiKey = EdsmAccount.instance.apiKeyFor('${params['name']}');
        return _get(
          Uri.https(edsmHost, '/api-commander-v1/get-ranks', {
            'commanderName': '${params['name']}',
            'apiKey': ?apiKey,
          }),
          const Duration(seconds: 15),
        );
      case DataKind.edsmCommanderPosition:
        final apiKey = EdsmAccount.instance.apiKeyFor('${params['name']}');
        return _get(
          Uri.https(edsmHost, '/api-logs-v1/get-position', {
            'commanderName': '${params['name']}',
            'showCoordinates': '1',
            'apiKey': ?apiKey,
          }),
          const Duration(seconds: 15),
        );
      case DataKind.edsmSystem:
        return _get(
          Uri.https(edsmHost, '/api-v1/system', {
            'systemName': '${params['name']}',
            'showInformation': '1',
            'showPrimaryStar': '1',
            'showPermit': '1',
          }),
          const Duration(seconds: 15),
        );
      case DataKind.spanshStations:
        return _postJson(
          Uri.https(spanshHost, '/api/stations/search'),
          params,
          const Duration(seconds: 30),
          client: _plain,
        );
      case DataKind.spanshSystems:
        return _postJson(
          Uri.https(spanshHost, '/api/systems/search'),
          params,
          const Duration(seconds: 30),
          client: _plain,
        );
      case DataKind.spanshRoute:
        return _spanshRoute(params);
      case DataKind.screenshot:
        // Read from disk, see `readThumbnail`; nothing to fetch.
        throw UnsupportedError('Photos are not fetched from the internet.');
      case DataKind.intraSearch:
        return _postJson(
          Uri.parse(intraApiUrl),
          params,
          const Duration(seconds: 30),
        );
    }
  }

  /// The I.N.T.R.A. API is asked with a JSON object in a POST request.
  Future<Object?> _postJson(
    final Uri uri,
    final Object? body,
    final Duration timeout, {
    final http.Client? client,
  }) async {
    final response = await (client ?? _client)
        .post(
          uri,
          headers: {..._headers, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(timeout);
    if (response.statusCode != 200) {
      throw http.ClientException('${uri.host} answered ${response.statusCode}');
    }
    return jsonDecode(response.body);
  }

  /// Starts a route job at Spansh and waits for its result: the jobs are
  /// answered with an id at once and are polled until they are done.
  Future<Object?> _spanshRoute(final Map<String, Object?> params) async {
    final path = _spanshRoutes['${params['route']}'];
    final form = params['form'];
    if (path == null || form is! Map) {
      throw ArgumentError('Unknown Spansh route request: $params');
    }
    final uri = Uri.https(spanshHost, path);
    final start = await _plain
        .post(
          uri,
          headers: _headers,
          body: {for (final e in form.entries) '${e.key}': '${e.value}'},
        )
        .timeout(const Duration(seconds: 30));
    final started = jsonDecode(start.body);
    if (start.statusCode != 202 && start.statusCode != 200 ||
        started is! Map ||
        started['job'] is! String) {
      final reason = started is Map ? started['error'] : null;
      throw http.ClientException(
        'Spansh refused the route${reason == null ? '' : ': $reason'}',
      );
    }
    final deadline = DateTime.now().add(spanshJobTimeout);
    final job = Uri.https(spanshHost, '/api/results/${started['job']}');
    while (true) {
      await Future<void>.delayed(spanshPollInterval);
      final response = await _plain
          .get(job, headers: _headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200 || response.statusCode == 202) {
        final body = jsonDecode(response.body);
        if (body is Map) {
          if (body['result'] != null) return body['result'];
          if (body['status'] == 'error' || body['error'] != null) {
            throw http.ClientException(
              'Spansh failed the route: ${body['error'] ?? body['reason']}',
            );
          }
        }
      } else if (response.statusCode != 404) {
        throw http.ClientException(
          '${job.host} answered ${response.statusCode}',
        );
      }
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('Spansh did not finish the route in time.');
      }
    }
  }

  Future<Object?> _get(final Uri uri, final Duration timeout) async {
    final response = await _client.get(uri, headers: _headers).timeout(timeout);
    if (response.statusCode != 200) {
      throw http.ClientException('${uri.host} answered ${response.statusCode}');
    }
    return jsonDecode(response.body);
  }
}
