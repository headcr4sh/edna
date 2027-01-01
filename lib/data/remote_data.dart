import 'package:edna/colonisation/construction_markets.dart'
    show compactMarkets;
import 'package:edna/colonisation/market_cache.dart';
import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode, utf8;

import 'package:edna/camera/gallery.dart' show readThumbnail;
import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/data/direct_fetchers.dart' show DirectFetchers;
import 'package:edna/galaxy_map/service_search.dart' show isColonySearch;
import 'package:edna/inara/inara_cache.dart' show inaraCacheTtl;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/network/response_cache.dart'
    show CacheUsage, Refused, ResponseCache, ednaDataFile, refusalKey;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

/// Fetches [kind] from the internet, [params] naming what.
typedef DataFetcher =
    Future<Object?> Function(DataKind kind, Map<String, Object?> params);

/// How long an answer of [kind] for [params] is believed.
Duration dataTtl(
  final DataKind kind, [
  final Map<String, Object?> params = const {},
]) => switch (kind) {
  DataKind.galnet => const Duration(minutes: 15),
  DataKind.edsmSearch => const Duration(days: 1),
  DataKind.edsmSystem => const Duration(days: 7),
  // EdsmApi already caches these and refreshes incomplete lists sooner.
  DataKind.edsmBodies => Duration.zero,
  // Commanders change rank now and then; EDSM is asked once an hour at most.
  DataKind.edsmCommander => const Duration(minutes: 60),
  // Inara asks to be asked rarely, see `inaraCacheTtl`.
  DataKind.inaraCommander => inaraCacheTtl,
  // Commanders move: a position is old news soon.
  DataKind.edsmCommanderPosition => const Duration(minutes: 5),
  // Its data changes daily; an hour spares it repeated questions.
  DataKind.intraSearch => const Duration(hours: 1),
  // Markets and services change slowly; stations come and go with the BGS.
  DataKind.spanshStations ||
  DataKind.spanshMarkets => const Duration(minutes: 30),
  // Colonies are founded over days and weeks, and the map asks for them
  // wherever it rests: a new one may be missing for a week.
  DataKind.spanshSystems when isColonySearch(params) => const Duration(days: 7),
  DataKind.spanshSystems => const Duration(days: 1),
  // The same plot is rarely wanted twice; do not keep it for long.
  DataKind.spanshRoute => const Duration(hours: 6),
  // Thumbnail requests include the file's modification time.
  DataKind.screenshot => const Duration(days: 30),
  // Frontier posts a few times a month; update notes are long.
  DataKind.frontierNews => const Duration(hours: 1),
  // Systems tick once or twice a day; the estimate moves after a tick.
  DataKind.edcasTick => const Duration(minutes: 30),
  // Commanders report organisms and codex finds over weeks; the catalog
  // grows by a few entries a day.
  DataKind.edastroSystem => const Duration(days: 1),
  // Live queries against the server's own data. Never copy them into the
  // persistent response cache, which can outlive a change of server.
  DataKind.deleteScreenshot ||
  DataKind.describeScreenshot ||
  DataKind.carrierRefresh ||
  DataKind.carrierRefreshStatus ||
  DataKind.editCarrierCargo ||
  DataKind.carrierHistory ||
  DataKind.sessionHistory ||
  DataKind.shipLoadout ||
  DataKind.logs ||
  DataKind.galaxyStars ||
  DataKind.colonyPlan ||
  DataKind.editStation ||
  DataKind.editSystemReserves ||
  DataKind.deleteEdsmBody ||
  DataKind.systemScans => Duration.zero,
};

/// Where data of the internet comes from, on servers and clients alike.
///
/// A server fetches it itself ([direct]); a client asks its server over the
/// WebSocket connection ([remote]) and never anybody else. Both keep what they
/// got in SQLite (see [ResponseCache]), so that an answer is looked up there
/// first and an outdated one still beats no answer when the source cannot be
/// reached. Browsers have no SQLite and keep answers in memory, for the
/// page's lifetime, believed as long as they would be there.
class RemoteData {
  RemoteData({this.direct, ResponseCache? cache, bool persist = true})
    : cache =
          cache ??
          (kIsWeb || !persist
              ? null
              : ResponseCache(
                  file: () => ednaDataFile('remote_data.db'),
                  // Each read names its own age, see [dataTtl]; what is
                  // older than the oldest believed goes, see `keepFor`.
                  maxAge: const Duration(days: 30),
                  keepFor: const Duration(days: 30),
                  table: 'remote_data',
                ));

  static final RemoteData instance = RemoteData(
    direct: (kind, params) => kind == DataKind.screenshot
        ? readThumbnail(params)
        : _fetchers.fetch(kind, params),
  );
  static final DirectFetchers _fetchers = DirectFetchers();

  /// How a server gets data from the internet; set where the fetchers live.
  DataFetcher? direct;

  /// How a client gets data from its server; `null` while it has none.
  DataFetcher? remote;

  final ResponseCache? cache;

  /// What browsers keep, with when it was got: believed as long as an answer
  /// kept in SQLite would be.
  final Map<String, ({DateTime at, Object? value})> _memory = {};

  static const _forever = Duration(days: 36500);

  /// The questions being answered, so that the same one asked again
  /// meanwhile waits for that answer instead of being sent once more.
  final Map<String, Future<Object?>> _inFlight = {};

  /// The data of [kind] for [params]: from the cache while that is fresh,
  /// otherwise from the source - and from an outdated cache entry if the
  /// source cannot be reached. Throws if there is nothing at all.
  Future<Object?> get(final DataKind kind, final Map<String, Object?> params) {
    if (kind == DataKind.spanshMarkets && params['cacheOnly'] == true) {
      if (remote != null) return _fetch(kind, params);
      return cache?.snapshots(marketPrefix) ?? Future.value(const []);
    }
    // A previous request may belong to another active commander or have
    // started before a new scan was committed.
    if (kind == DataKind.systemScans ||
        kind == DataKind.colonyPlan ||
        kind == DataKind.editStation ||
        kind == DataKind.editSystemReserves ||
        kind == DataKind.deleteEdsmBody ||
        kind == DataKind.edsmBodies && params['cacheOnly'] == true ||
        kind == DataKind.deleteScreenshot ||
        kind == DataKind.describeScreenshot ||
        kind == DataKind.carrierRefresh ||
        kind == DataKind.carrierRefreshStatus ||
        kind == DataKind.editCarrierCargo ||
        kind == DataKind.carrierHistory ||
        kind == DataKind.sessionHistory ||
        kind == DataKind.shipLoadout) {
      return _fetch(kind, params);
    }
    final key = _key(kind, params);
    return _inFlight[key] ??= _get(key, kind, params).whenComplete(() {
      // Not `=>`: the removed future would be waited for - by itself.
      _inFlight.remove(key);
    });
  }

  /// Like [get], but an outdated answer is given at once, and the source is
  /// asked behind it: the new answer is there the next time. For what is
  /// shown and does no harm when old, like a profile picture.
  Future<Object?> getKeptFirst(
    final DataKind kind,
    final Map<String, Object?> params,
  ) async {
    final kept = await _read(_key(kind, params), _forever);
    if (kept?.value == null) return get(kind, params);
    // Asks nobody while the answer is fresh.
    get(kind, params).ignore();
    return kept!.value;
  }

  String _key(final DataKind kind, final Map<String, Object?> params) =>
      '${kind.name}:${jsonEncode(switch (kind) {
        // The same commander, however the name is written.
        DataKind.edsmCommander || DataKind.edsmCommanderPosition || DataKind.inaraCommander => {...params, 'name': commanderKey('${params['name']}')},
        _ => params,
      })}';

  /// Caches an answer returned by a successful update under its lookup key.
  Future<void> remember(
    final DataKind kind,
    final Map<String, Object?> params,
    final Object? value,
  ) async {
    final key = _key(kind, params);
    await _inFlight[key]?.then<void>((_) {}, onError: (Object _) {});
    await _write(key, value);
  }

  /// How much is kept.
  Future<CacheUsage> usage() async =>
      await cache?.usage() ??
      (
        entries: _memory.length,
        bytes: _memory.entries.fold<int>(
          0,
          (final sum, final e) =>
              sum + utf8.encode(e.key + jsonEncode(e.value.value)).length,
        ),
      );

  /// Forgets every answer kept, of earlier runs too.
  Future<void> clear() async {
    _memory.clear();
    await cache?.clear(unused: true);
  }

  Future<Object?> _get(
    final String key,
    final DataKind kind,
    final Map<String, Object?> params,
  ) async {
    final ttl = dataTtl(kind, params);
    if (ttl == Duration.zero) return _fetch(kind, params);
    final fresh = await _read(key, ttl);
    if (fresh != null) {
      return fresh.value;
    }
    // A refusal is believed as long as an answer would be: asked again, the
    // source would refuse again.
    final refused = await _read(refusalKey(key), ttl);
    if (refused != null) {
      final stale = await _read(key, _forever);
      if (stale != null) return stale.value;
      final value = refused.value;
      final status = value is Map ? value['status'] : null;
      throw Refused(
        status is int ? status : 400,
        '${kind.name} was refused (HTTP $status)',
      );
    }
    try {
      final data = await _fetch(kind, params);
      await _write(key, data);
      return data;
    } on Object catch (error) {
      if (error is Refused) {
        await _write(refusalKey(key), <String, Object?>{
          'status': error.status,
        });
      }
      final stale = await _read(key, _forever);
      if (stale != null) {
        debugPrint('E.D.N.A. data: ${kind.name} is outdated: $error');
        return stale.value;
      }
      rethrow;
    }
  }

  Future<Object?> _fetch(
    final DataKind kind,
    final Map<String, Object?> params,
  ) {
    final fetch = remote ?? (ExternalAccess.allowed ? direct : null);
    if (fetch == null) {
      throw StateError(
        ExternalAccess.allowed
            ? 'No way to fetch ${kind.name}.'
            : 'Not connected to the E.D.N.A. server.',
      );
    }
    final answer = fetch(kind, params);
    if (remote == null && cache != null && kind == DataKind.spanshStations) {
      return answer.then((response) async {
        if (response case {'results': List<dynamic> rows}) {
          await rememberMarkets(cache, compactMarkets(rows));
        }
        return response;
      });
    }
    if (remote == null && kind == DataKind.spanshMarkets) {
      return answer.then((rows) async {
        if (rows is List) await rememberMarkets(cache, rows);
        return rows;
      });
    }
    return answer;
  }

  Future<({Object? value})?> _read(final String key, final Duration age) async {
    final db = cache;
    if (db == null) {
      final kept = _memory[key];
      return kept == null || DateTime.now().difference(kept.at) > age
          ? null
          : (value: kept.value);
    }
    final row = await db.read(key, maxAge: age);
    return row == null ? null : (value: row['data']);
  }

  Future<void> _write(final String key, final Object? data) async {
    final db = cache;
    if (db == null) {
      _memory[key] = (at: DateTime.now(), value: jsonDecode(jsonEncode(data)));
      return;
    }
    await db.write(key, <String, Object?>{'data': data});
  }
}

/// The requests a client has sent to its server and waits for the answers of.
class DataChannel {
  int _next = 0;
  final Map<String, Completer<Object?>> _pending = {};

  /// Sends [request] (given its id) and waits for [complete] to be called.
  Future<Object?> request(
    final void Function(String id) send, {
    final Duration timeout = const Duration(seconds: 30),
  }) {
    final id = '${_next++}';
    final completer = Completer<Object?>();
    _pending[id] = completer;
    try {
      send(id);
    } on Object {
      _pending.remove(id);
      rethrow;
    }
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(id);
        throw TimeoutException('The E.D.N.A. server did not answer.');
      },
    );
  }

  void complete(final String id, {final Object? data, final String? error}) {
    final completer = _pending.remove(id);
    if (completer == null) return;
    if (error != null) {
      completer.completeError(Exception(error));
    } else {
      completer.complete(data);
    }
  }

  /// Fails everything which waits, e.g. because the connection is gone.
  void failAll(final String reason) {
    for (final completer in _pending.values) {
      completer.completeError(Exception(reason));
    }
    _pending.clear();
  }
}
