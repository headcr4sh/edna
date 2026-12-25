import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'dart:async' show TimeoutException;
import 'dart:math' show min;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'dart:ui' show Locale;

import 'package:edna/carrier/carrier_data_stub.dart'
    if (dart.library.io) 'package:edna/carrier/carrier_data_io.dart';
import 'package:edna/colonisation/raven_colonial.dart'
    show
        RavenBuildTypes,
        RavenRegistrationException,
        ravenBuildTypesUrl,
        ravenColonialApiHost,
        ravenColonialLimiter,
        ravenProjectFields,
        rememberRavenProject;
import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot;
import 'package:edna/colonisation/raven_colonial_sync.dart'
    show RavenColonialSync;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart' show commanderKey, sameCommander;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/edastro/edastro.dart'
    as edastro
    show edastroHost, edastroLimiter, edastroPoiFields;
import 'package:edna/edcas/edcas.dart' show edcasApiHost, edcasTickFields;
import 'package:edna/edsm/edsm_api.dart' show EdsmApi;
import 'package:edna/galaxy_map/service_search.dart'
    show isColonySearch, trimSpanshSystems;
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/system_address.dart' show parseSystemAddress;
import 'package:edna/system_map/system_body.dart' show EdsmStatus, SystemMap;
import 'package:edna/galaxy_map/galaxy_stars_stub.dart'
    if (dart.library.io) 'package:edna/galaxy_map/galaxy_stars_io.dart'
    show
        detachStations,
        editFacility,
        editStation,
        editSystemReserves,
        readGalaxyStars,
        readSystemScans;
import 'package:edna/inara/inara_commander.dart' show fetchInaraCommander;
import 'package:edna/intra/intra_model.dart' show intraApiUrl;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:edna/network/rate_limiter.dart';
import 'package:edna/network/response_cache.dart' show Refused, failureOf;
import 'package:edna/edsm/edsm_client.dart' show EdsmClient;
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
          // Answers, with the articles in English: Galnet has no Italian.
          'it' => 'it-IT',
          _ => lang,
        };
}

/// Fetches data from Galnet, EDSM, Spansh, I.N.T.R.A., Raven Colonial,
/// EDCAS and EDAstro.
/// Only servers do this, see
/// [ExternalAccess]; clients ask their server for it.
class DirectFetchers {
  DirectFetchers({
    final http.Client? client,
    this.edsmHost = 'www.edsm.net',
    this.spanshHost = 'spansh.co.uk',
    this.ravenHost = ravenColonialApiHost,
    final RateLimiter? ravenLimiter,
    this.edcasHost = edcasApiHost,
    final bool Function()? edcasAllowed,
    final bool Function()? coloniesAllowed,
    this.edastroHost = edastro.edastroHost,
    final bool Function()? edastroAllowed,
    final RateLimiter? edastroLimiter,
    this.spanshPollInterval = const Duration(seconds: 2),
    this.spanshJobTimeout = const Duration(minutes: 3),
    final Duration minGap = const Duration(seconds: 1),
    final DateTime Function()? clock,
  }) // EDSM is asked through its limiter, see `edsmLimiter`.
  : _client = EdsmClient(client),
       _plain = LoggingClient(client ?? http.Client()),
       _clock = clock ?? DateTime.now,
       _edcasAllowed = edcasAllowed ?? (() => EdnaAppSettings().edcasFetchData),
       _coloniesAllowed =
           coloniesAllowed ?? (() => EdnaAppSettings().spanshColonies),
       _edastroAllowed =
           edastroAllowed ?? (() => EdnaAppSettings().edastroFetchData),
       _edastroLimiter = edastroLimiter ?? edastro.edastroLimiter,
       _spanshLimiter = RateLimiter('Spansh', minGap: minGap, clock: clock),
       _intraLimiter = RateLimiter('I.N.T.R.A.', minGap: minGap, clock: clock),
       _ravenLimiter = ravenLimiter ?? ravenColonialLimiter,
       // The `Crawl-delay` of its robots.txt.
       _edcasLimiter = RateLimiter('EDCAS', minGap: minGap * 5, clock: clock);

  final DateTime Function() _clock;

  final http.Client _client;
  late final _edsm = EdsmApi(client: _client, host: edsmHost);

  /// For services which need no throttle.
  final http.Client _plain;
  final String edsmHost;
  final String spanshHost;
  final String ravenHost;
  final String edcasHost;
  final String edastroHost;

  /// Whether the player lets E.D.N.A. ask EDAstro, see
  /// `EdnaAppSettings.edastroFetchData`.
  final bool Function() _edastroAllowed;

  /// Shared with the uploads, see `edastroLimiter`.
  final RateLimiter _edastroLimiter;
  late final http.Client _edastro = RateLimitedClient(_plain, _edastroLimiter);

  /// Whether the player allowed asking Spansh for colonies, see
  /// `EdnaAppSettings.spanshColonies`.
  final bool Function() _coloniesAllowed;

  /// Whether the player allowed asking EDCAS, see
  /// `EdnaAppSettings.edcasFetchData`.
  final bool Function() _edcasAllowed;

  /// Spansh and I.N.T.R.A. publish no limits: each is asked a second apart
  /// at the most, and not at all while it asked to wait.
  final RateLimiter _spanshLimiter;
  final RateLimiter _intraLimiter;
  late final http.Client _spansh = RateLimitedClient(_plain, _spanshLimiter);
  late final http.Client _intra = RateLimitedClient(_plain, _intraLimiter);

  /// Raven Colonial publishes no limits either: two seconds apart at most.
  final RateLimiter _ravenLimiter;
  late final http.Client _raven = RateLimitedClient(_plain, _ravenLimiter);

  /// EDCAS publishes no API for other tools: five seconds apart at most.
  final RateLimiter _edcasLimiter;
  late final http.Client _edcas = RateLimitedClient(_plain, _edcasLimiter);

  /// How long a Spansh job is first waited for before it is asked whether it
  /// is done - the wait grows from there to five times as long - and how
  /// long it is waited for in all.
  final Duration spanshPollInterval;
  final Duration spanshJobTimeout;

  /// How many times in a row Spansh may not know a route job: it can take a
  /// moment until a new job is found, an unknown one is never found.
  static const int spanshUnknownJobPolls = 3;

  /// The plotters of Spansh by the name of a `DataKind.spanshRoute` request.
  static const Map<String, String> _spanshRoutes = {
    'neutron': '/api/route',
    'galaxy': '/api/generic/route',
    'carrier': '/api/fleetcarrier/route',
  };

  Map<String, String> get _headers => {'User-Agent': ednaUserAgent};

  /// Whether [name] is the commander of the journal this server reads.
  static bool _isOwnCommander(final Object? name) {
    final own = SessionStorage().commander?.name;
    return name is String && own != null && sameCommander(name, own);
  }

  /// Fetches [kind] for [params]. Errors name the host asked, never the
  /// whole address: EDSM requests carry the player's API key in theirs.
  Future<Object?> fetch(
    final DataKind kind,
    final Map<String, Object?> params,
  ) async {
    try {
      return await _fetch(kind, params);
    } on Refused catch (e) {
      final uri = e.uri;
      if (uri == null) rethrow;
      throw Refused(e.status, '${uri.host}: ${e.message}');
    } on http.ClientException catch (e) {
      // Not [RateLimited] either: it names no address.
      final uri = e.uri;
      if (uri == null) rethrow;
      throw http.ClientException('${uri.host}: ${e.message}');
    }
  }

  Future<Object?> _fetch(
    final DataKind kind,
    final Map<String, Object?> params,
  ) async {
    ExternalAccess.require(switch (kind) {
      DataKind.galnet => 'Galnet',
      DataKind.frontierNews => 'Frontier news',
      DataKind.carrierRefresh => 'Frontier Companion API',
      DataKind.intraSearch => 'I.N.T.R.A.',
      DataKind.spanshStations ||
      DataKind.spanshSystems ||
      DataKind.spanshRoute => 'Spansh',
      DataKind.screenshot ||
      DataKind.deleteScreenshot ||
      DataKind.describeScreenshot => 'photos',
      DataKind.logs => 'the log',
      DataKind.galaxyStars ||
      DataKind.editStation ||
      DataKind.editSystemReserves ||
      DataKind.systemScans ||
      DataKind.carrierHistory => 'the galaxy database',
      DataKind.carrierRefreshStatus => 'the Carrier refresh status',
      DataKind.ravenProject ||
      DataKind.ravenBuildTypes ||
      DataKind.ravenRegistration ||
      DataKind.ravenRegister => 'Raven Colonial',
      DataKind.edcasTick => 'EDCAS',
      DataKind.edastroSystem => 'EDAstro',
      DataKind.inaraCommander => 'Inara',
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
      // Other commanders only: what EDSM knows of the player's own, the
      // journal and the Frontier Companion API tell first hand. So no key of
      // the player goes along either.
      case DataKind.edsmCommander:
        if (_isOwnCommander(params['name'])) return null;
        return _get(
          Uri.https(edsmHost, '/api-commander-v1/get-ranks', {
            'commanderName': commanderKey('${params['name']}'),
          }),
          const Duration(seconds: 15),
        );
      case DataKind.inaraCommander:
        return fetchInaraCommander(
          '${params['name']}',
          own: _isOwnCommander(params['name']),
        );
      case DataKind.edsmCommanderPosition:
        if (_isOwnCommander(params['name'])) return null;
        return _get(
          Uri.https(edsmHost, '/api-logs-v1/get-position', {
            'commanderName': commanderKey('${params['name']}'),
            'showCoordinates': '1',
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
      case DataKind.deleteEdsmBody:
        final name = params['name'];
        final id = params['edsmId'];
        final address = parseSystemAddress(params['address']);
        if (name is! String ||
            name.isEmpty ||
            id is! int ||
            id <= 0 ||
            (params['address'] != null && address == null)) {
          throw ArgumentError('Invalid EDSM body');
        }
        final changed = await _edsm.deleteCachedBody(
          name,
          id,
          address: address,
          detachStations: detachStations,
        );
        if (changed) GalaxyCellChanges.local.publishEdsmChange(name);
        return changed;
      case DataKind.edsmBodies:
        final name = (params['name'] as String?)?.trim();
        final address = parseSystemAddress(params['address']);
        if (name == null ||
            name.isEmpty ||
            (params['address'] != null && address == null)) {
          throw ArgumentError('Invalid system map request');
        }
        final answer = params['cacheOnly'] == true
            ? await _edsm.cachedBodies(name)
            : await _edsm.bodies(name);
        // The endpoint looks up a name. Never attach a namesake's bodies
        // to the address selected in the galaxy database.
        final mismatch =
            address != null &&
            answer.address != null &&
            address != answer.address;
        return SystemMap(
          name: name,
          address: address ?? answer.address,
          edsm: mismatch ? EdsmStatus.unavailable : answer.status,
          bodyCount: mismatch ? null : answer.bodyCount,
          bodies: mismatch
              ? const []
              : SystemMap.mergeBodies(answer.bodies, const []),
        ).toJson();
      case DataKind.spanshStations:
        return _postJson(
          Uri.https(spanshHost, '/api/stations/search'),
          params,
          const Duration(seconds: 30),
          client: _spansh,
        );
      case DataKind.spanshSystems:
        if (isColonySearch(params) && !_coloniesAllowed()) {
          // Not a [Refused]: that would be cached, and outlast the switch.
          throw StateError(
            'Spansh colonies are switched off in the preferences.',
          );
        }
        return trimSpanshSystems(
          await _postJson(
            Uri.https(spanshHost, '/api/systems/search'),
            params,
            const Duration(seconds: 30),
            client: _spansh,
          ),
        );
      case DataKind.spanshRoute:
        return _spanshRoute(params);
      case DataKind.screenshot:
      case DataKind.deleteScreenshot:
      case DataKind.describeScreenshot:
        // Read from disk, see `readThumbnail`; nothing to fetch.
        throw UnsupportedError('Photos are not fetched from the internet.');
      case DataKind.intraSearch:
        return _postJson(
          Uri.parse(intraApiUrl),
          params,
          const Duration(seconds: 30),
          client: _intra,
        );
      case DataKind.ravenProject:
        return _ravenProject(params);
      case DataKind.ravenBuildTypes:
        final rows = await _get(
          Uri.parse(ravenBuildTypesUrl),
          const Duration(seconds: 15),
        );
        if (rows is! List) {
          throw const FormatException('Invalid Raven build types');
        }
        return {
          for (final row in rows)
            if (row case {
              'buildType': final String id,
              'displayName': final String name,
              'location': final String location,
            })
              id: {
                'name': name,
                'orbital': location == 'orbital',
                'layouts': switch (row['layouts']) {
                  final List<Object?> layouts =>
                    layouts.whereType<String>().toList(),
                  _ => const <String>[],
                },
              },
        };
      case DataKind.ravenRegistration || DataKind.ravenRegister:
        // Clients may run a different build than their server.
        if (!EdnaAppSettings.communityUploads) {
          throw UnsupportedError('Raven Colonial registration is disabled');
        }
        return _ravenRegistration(kind, params);
      case DataKind.edcasTick:
        return _edcasTick(params);
      case DataKind.edastroSystem:
        return _edastroSystem(params);
      case DataKind.logs:
        // Read from the log of the server, see `LogStore.answer`.
        throw UnsupportedError('The log is not fetched from the internet.');
      case DataKind.galaxyStars:
        return readGalaxyStars(params);
      case DataKind.editSystemReserves:
        final address = parseSystemAddress(params['address']);
        if (address == null || !params.containsKey('reserveLevel')) {
          throw ArgumentError('Invalid system reserve update');
        }
        return editSystemReserves(address, params['reserveLevel'] as String?);
      case DataKind.editStation:
        final market = params['marketId'];
        if (market is! int || market <= 0) {
          throw ArgumentError('Invalid market');
        }
        if (params['facility'] case final Map<String, Object?> fields) {
          return editFacility(market, fields);
        }
        if (params['delete'] == true) return editStation(market, null);
        final replacement = (params['name'] as String?)?.trim();
        if (replacement == null ||
            replacement.isEmpty ||
            replacement.contains(RegExp(r'[\x00-\x1f]'))) {
          throw ArgumentError('Invalid station name');
        }
        return editStation(market, replacement);
      case DataKind.systemScans:
        final name = (params['name'] as String?)?.trim();
        final address = parseSystemAddress(params['address']);
        if (address == null || name == null || name.isEmpty) {
          throw ArgumentError('Invalid system scan request');
        }
        return readSystemScans(name, address);
      case DataKind.carrierRefresh:
        return refreshCarrier();
      case DataKind.carrierRefreshStatus:
        return carrierRefreshStatus();
      case DataKind.carrierHistory:
        return readCarrierHistory(params);
    }
  }

  Future<Object?> _ravenRegistration(
    final DataKind kind,
    final Map<String, Object?> params,
  ) async {
    final market = params['marketId'];
    ConstructionDepot? trackedDepot() => SessionStorage().colonisation.depots
        .where((d) => d.marketId == market && d.active)
        .firstOrNull;

    try {
      final depot = trackedDepot();
      if (depot == null) {
        throw const RavenRegistrationException('depotUnavailable');
      }
      final sync = RavenColonialSync.instance;
      if (kind == DataKind.ravenRegistration) {
        final options = await sync.registrationOptions(depot, _ravenBuildTypes);
        if (options.project case final project?) {
          await rememberRavenProject(depot, project);
        }
        return options.toJson();
      }
      final project = await sync.register(
        trackedDepot,
        _ravenBuildTypes,
        buildName: params['buildName'] as String? ?? '',
        buildType: params['buildType'] as String?,
        planId: params['planId'] as String?,
      );
      await rememberRavenProject(depot, project);
      return project.toJson();
    } on RavenRegistrationException catch (error) {
      return {'error': error.reason};
    }
  }

  Future<RavenBuildTypes> _ravenBuildTypes() async {
    final data = await RemoteData.instance.get(DataKind.ravenBuildTypes, {});
    if (data is! Map || data.isEmpty) {
      throw const FormatException('No Raven build types');
    }
    return {
      for (final entry in data.entries)
        if ((entry.key, entry.value) case (
          final String id,
          {
            'name': final String name,
            'orbital': final bool orbital,
            'layouts': final List<Object?> layouts,
          },
        ))
          id: (
            name: name,
            orbital: orbital,
            layouts: layouts
                .whereType<String>()
                .map((s) => s.toLowerCase())
                .toSet(),
          ),
    };
  }

  /// The project at a construction site, `null` if Raven Colonial tracks
  /// none there. The current view asks for the ID only. Older clients
  /// still receive the fields their project panel displays.
  Future<Object?> _ravenProject(final Map<String, Object?> params) async {
    final system = (params['systemAddress'] as num?)?.toInt();
    final market = (params['marketId'] as num?)?.toInt();
    if (system == null || market == null) {
      throw ArgumentError('Unknown Raven Colonial request: $params');
    }
    final uri = Uri.https(ravenHost, '/api/System/$system/$market');
    final response = await _raven
        .get(uri, headers: {..._headers, 'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 404) {
      // Its answer for "no project here": Raven Colonial is well.
      _ravenLimiter.succeeded();
      return null;
    }
    // Raven Colonial failing is a reason to ask it less, not again soon;
    // a 503 the limiter saw itself.
    final status = response.statusCode;
    if (status >= 500 && status != 503) _ravenLimiter.failed();
    final body = response.statusCode == 200 ? _tryJson(response.body) : null;
    if (body is! Map) {
      throw failureOf(uri, response.statusCode);
    }
    if (params['linkOnly'] == true) return {'buildId': body['buildId']};
    final carriers = body['linkedFC'];
    return {
      for (final field in ravenProjectFields)
        if (body.containsKey(field)) field: body[field],
      // Of the carriers, their names.
      if (carriers is List)
        'linkedFC': [
          for (final fc in carriers)
            if (fc is Map)
              {'displayName': ?fc['displayName'], 'name': ?fc['name']},
        ],
    };
  }

  /// The tick prediction of a system, `null` if EDCAS knows too little -
  /// or does not know the system. Nothing goes to EDCAS unless the player
  /// allowed it.
  Future<Object?> _edcasTick(final Map<String, Object?> params) async {
    if (!_edcasAllowed()) {
      // Not a [Refused]: that would be cached, and outlast the switch.
      throw StateError('EDCAS is switched off in the preferences.');
    }
    final system = (params['systemAddress'] as num?)?.toInt();
    if (system == null) {
      throw ArgumentError('Unknown EDCAS request: $params');
    }
    final uri = Uri.https(edcasHost, '/api/v1/systems/$system/tick-prediction');
    final response = await _edcas
        .get(uri, headers: {..._headers, 'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    final status = response.statusCode;
    if (status == 404) {
      // A system EDCAS has no readings of: it is well.
      _edcasLimiter.succeeded();
      return null;
    }
    if (status >= 500 && status != 503) _edcasLimiter.failed();
    if (status != 200) throw failureOf(uri, status);
    // `null`: too few ticks seen there to tell.
    if (response.body.trim() == 'null') return null;
    final body = _tryJson(response.body);
    if (body is! Map) throw failureOf(uri, status);
    return {
      for (final field in edcasTickFields)
        if (body.containsKey(field)) field: body[field],
    };
  }

  /// What EDAstro knows about a system: its details, its entry in the
  /// Galactic Exploration Catalog and - when it has none and a position is
  /// given - the nearest entry. Only what E.D.N.A. shows is kept.
  Future<Object?> _edastroSystem(final Map<String, Object?> params) async {
    if (!_edastroAllowed()) {
      // Not a [Refused]: that would be cached, and outlast the switch.
      throw StateError('EDAstro is switched off in the preferences.');
    }
    final system = parseSystemAddress(params['systemAddress']);
    if (system == null) {
      throw ArgumentError('Unknown EDAstro request: $params');
    }
    final details = await _edastroGet('/api/starsystem', {'q': '$system'});
    final poi = await _edastroGet('/gec/json/id64/$system');
    final (x, y, z) = (params['x'], params['y'], params['z']);
    final nearest = poi is! Map && x is num && y is num && z is num
        ? await _edastroGet('/gec/json/nearest/$x/$y/$z')
        : null;
    Map<String, Object?>? poiOf(final Object? j) =>
        j is Map && j['name'] != null
        ? {
            for (final f in edastro.edastroPoiFields)
              if (j.containsKey(f)) f: j[f],
          }
        : null;
    final d = details is List && details.isNotEmpty ? details.first : details;
    return {
      'poi': ?poiOf(poi),
      'nearest': ?poiOf(nearest),
      if (d is Map && d['codex'] is List)
        'codex': [
          for (final c in d['codex'] as List)
            if (c is Map)
              {
                'codexname': c['codexname'],
                'codexname_local': c['codexname_local'],
                'reportedOn': c['reportedOn'],
              },
        ],
      if (d is Map && d['planets'] is List)
        'planets': [
          for (final p in d['planets'] as List)
            if (p is Map &&
                p['organic'] is List &&
                (p['organic'] as List).isNotEmpty)
              {
                'name': p['name'],
                'organic': [
                  for (final o in p['organic'] as List)
                    if (o is Map)
                      {
                        'species': o['species'],
                        'species_local': o['species_local'],
                        'lastSeen': o['lastSeen'],
                      },
                ],
              },
        ],
    };
  }

  /// One answer of EDAstro; `{}` and `[]` are its "nothing known".
  Future<Object?> _edastroGet(
    final String path, [
    final Map<String, String>? query,
  ]) async {
    final uri = Uri.https(edastroHost, path, query);
    final response = await _edastro
        .get(uri, headers: {..._headers, 'Accept': 'application/json'})
        .timeout(const Duration(seconds: 20));
    final status = response.statusCode;
    if (status >= 500 && status != 503) _edastroLimiter.failed();
    if (status != 200) throw failureOf(uri, status);
    final body = _tryJson(response.body);
    if (body == null) throw failureOf(uri, status);
    return body;
  }

  /// Spansh and I.N.T.R.A. are asked with a JSON object in a POST request.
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
      throw failureOf(uri, response.statusCode);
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
    final start = await _spansh
        .post(
          uri,
          headers: _headers,
          body: {for (final e in form.entries) '${e.key}': '${e.value}'},
        )
        .timeout(const Duration(seconds: 30));
    final started = _tryJson(start.body);
    if (start.statusCode != 202 && start.statusCode != 200 ||
        started is! Map ||
        started['job'] is! String) {
      final reason = started is Map ? started['error'] : null;
      throw failureOf(
        uri,
        start.statusCode,
        reason == null ? null : 'Spansh refused the route: $reason',
      );
    }
    final deadline = _clock().add(spanshJobTimeout);
    final job = Uri.https(spanshHost, '/api/results/${started['job']}');
    var interval = spanshPollInterval;
    var unknown = 0;
    while (true) {
      // Wait longer and longer, and as long as Spansh asked to.
      var wait = interval;
      interval = Duration(
        microseconds: min(
          interval.inMicroseconds * 3 ~/ 2,
          spanshPollInterval.inMicroseconds * 5,
        ),
      );
      final blocked = _spanshLimiter.blockedUntil;
      if (blocked != null) {
        if (blocked.isAfter(deadline)) throw RateLimited('Spansh', blocked);
        final until = blocked.difference(_clock());
        if (until > wait) wait = until;
      }
      await Future<void>.delayed(wait);
      final response = await _spansh
          .get(job, headers: _headers)
          .timeout(const Duration(seconds: 30));
      final status = response.statusCode;
      if (status == 404) {
        if (++unknown >= spanshUnknownJobPolls) {
          throw http.ClientException('Spansh does not know the route job.');
        }
      } else if (status == 429 || status == 503) {
        // Asked to wait: the throttle knows until when.
      } else if (status == 200 || status == 202) {
        unknown = 0;
        final body = _tryJson(response.body);
        if (body is Map) {
          if (body['result'] != null) return body['result'];
          if (body['status'] == 'error' || body['error'] != null) {
            throw http.ClientException(
              'Spansh failed the route: ${body['error'] ?? body['reason']}',
            );
          }
        }
      } else {
        throw http.ClientException('${job.host} answered $status');
      }
      if (_clock().isAfter(deadline)) {
        throw TimeoutException('Spansh did not finish the route in time.');
      }
    }
  }

  static Object? _tryJson(final String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  Future<Object?> _get(final Uri uri, final Duration timeout) async {
    final response = await _client.get(uri, headers: _headers).timeout(timeout);
    if (response.statusCode != 200) {
      throw failureOf(uri, response.statusCode);
    }
    return jsonDecode(response.body);
  }
}
