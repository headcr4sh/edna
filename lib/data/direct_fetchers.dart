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
  final lang = language.toLowerCase();
  final fullLang = country != null && country.isNotEmpty
      ? '$lang-${country.toUpperCase()}'
      : switch (lang) {
          'en' => 'en-US',
          'de' => 'de-DE',
          'fr' => 'fr-FR',
          'es' => 'es-ES',
          'ru' => 'ru-RU',
          _ => lang,
        };
  return '${_galnet.replaceFirst('{{language}}', fullLang)}'
      '?&sort=-published_at&page[offset]=$offset&page[limit]=$limit';
}

/// Fetches data from Galnet, EDSM and I.N.T.R.A. Only servers do this, see
/// [ExternalAccess]; clients ask their server for it.
class DirectFetchers {
  DirectFetchers({final http.Client? client, this.edsmHost = 'www.edsm.net'})
    // EDSM is asked through its throttle, see `EdsmThrottle`.
    : _client = EdsmClient(client);

  final http.Client _client;
  final String edsmHost;

  Map<String, String> get _headers => {'User-Agent': 'E.D.N.A./$ednaVersion'};

  Future<Object?> fetch(
    final DataKind kind,
    final Map<String, Object?> params,
  ) async {
    ExternalAccess.require(switch (kind) {
      DataKind.galnet => 'Galnet',
      DataKind.intraSearch => 'I.N.T.R.A.',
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
    final Duration timeout,
  ) async {
    final response = await _client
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

  Future<Object?> _get(final Uri uri, final Duration timeout) async {
    final response = await _client.get(uri, headers: _headers).timeout(timeout);
    if (response.statusCode != 200) {
      throw http.ClientException('${uri.host} answered ${response.statusCode}');
    }
    return jsonDecode(response.body);
  }
}
