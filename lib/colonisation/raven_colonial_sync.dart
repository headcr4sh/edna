import 'dart:async'
    show Completer, StreamSubscription, TimeoutException, Timer, unawaited;
import 'dart:collection' show Queue, SplayTreeMap;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/colonisation/colonisation_tracker.dart'
    show commoditySymbol;
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/commander_match.dart';
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/rate_limiter.dart';
import 'package:edna/network/service_health.dart' show ServiceHealth;
import 'package:edna/player_journal/event_record/player_journal_event_record.dart'
    show PlayerJournalEventRecord;
import 'package:edna/player_journal/journal_game.dart' show JournalGame;
import 'package:edna/player_journal/player_journal_event_record_source.dart';
import 'package:edna/player_journal/telepresence.dart';
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;
import 'package:http/http.dart' as http;

typedef _Site = ({int system, int market});
typedef _Update = ({
  _Site site,
  String commander,
  String key,
  Map<String, Object?> body,
  String? snapshot,
});

enum RavenSyncResult { idle, sent, waiting, failed }

/// Shares live depot snapshots and delivery receipts from the server journal.
final class RavenColonialSync extends ChangeNotifier {
  RavenColonialSync({http.Client? client, RateLimiter? limiter})
    : _client = client ?? http.Client(),
      _limiter = limiter ?? ravenColonialLimiter;

  static final instance = RavenColonialSync();

  final http.Client _client;
  final RateLimiter _limiter;
  final _settings = EdnaAppSettings();
  final _crew = JournalTelepresence();
  final _queue = Queue<_Update>();
  final _seenReceipts = <String>{};
  final _snapshots = <_Site, String>{};
  final _projects = <_Site, ({DateTime until, Map<String, dynamic>? data})>{};
  StreamSubscription<PlayerJournalEventRecord>? _journal;
  Timer? _timer;
  bool _sending = false;
  int _generation = 0;
  int? _system;
  _Site? _docked;
  String? _commander;
  String? _key;
  bool _enabled = false;
  final _game = JournalGame();

  /// The live galaxy of game 4.0 or later, as the journal told: not a beta,
  /// the legacy game, an Operation or CQC.
  bool get _live => _game.version != null && _game.isLive;
  ({String key, String? commander, DateTime until})? _verified;

  RavenSyncResult result = RavenSyncResult.idle;
  String? get commander => _commander;
  String? get account => _verified?.commander;

  CommanderMatch get match {
    final key = _settings.ravenApiKey;
    if (key == null) return CommanderMatch.notConfigured;
    if (_commander == null) return CommanderMatch.noCommander;
    final checked = _verified;
    if (checked == null ||
        checked.key != key ||
        !checked.until.isAfter(DateTime.now())) {
      return result == RavenSyncResult.failed
          ? CommanderMatch.unavailable
          : CommanderMatch.checking;
    }
    return sameCommander(checked.commander, _commander)
        ? CommanderMatch.match
        : CommanderMatch.mismatch;
  }

  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    _key = _settings.ravenApiKey;
    _enabled = _settings.ravenSync;
    _settings.addListener(_settingsChanged);
    _journal = source.stream().listen(
      _onEvent,
      onError: (Object _) => _report(RavenSyncResult.failed),
    );
    _report(RavenSyncResult.idle);
  }

  void stop() {
    _resetQueue();
    unawaited(_journal?.cancel());
    _journal = null;
    _settings.removeListener(_settingsChanged);
    _commander = null;
    _system = null;
    _docked = null;
    _game.clear();
    _crew.active = false;
    _verified = null;
    _projects.clear();
    _snapshots.clear();
  }

  void _settingsChanged() {
    final key = _settings.ravenApiKey;
    final enabled = _settings.ravenSync;
    if (key == _key && enabled == _enabled) return;
    _key = key;
    _enabled = enabled;
    _verified = null;
    _projects.clear();
    _snapshots.clear();
    _resetQueue();
    _report(RavenSyncResult.idle);
  }

  void _resetQueue() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _queue.clear();
  }

  void _onEvent(final PlayerJournalEventRecord record) {
    final json = record.rawJson;
    _crew.ignores(json);
    if (_crew.active) {
      _docked = null;
      return;
    }
    if (_game.track(json)) {
      // Where the player was in one mode says nothing of the other.
      _system = null;
      _docked = null;
    }
    switch (record.event) {
      case 'Fileheader' || 'LoadGame':
        if (record.event == 'Fileheader' && json['part'] != 1) return;
        _system = null;
        _docked = null;
        _setCommander(
          record.event == 'LoadGame'
              ? record.string('Commander') ?? _commander
              : null,
        );
      case 'Commander' || 'NewCommander':
        _setCommander(record.string('Name'));
      case 'Location' || 'Docked' || 'FSDJump' || 'CarrierJump':
        _system = record.integer('SystemAddress') ?? _system;
        final previous = _docked;
        final market = record.integer('MarketID');
        final system = _system;
        _docked =
            (record.event == 'Docked' || json['Docked'] == true) &&
                market != null &&
                market > 0 &&
                system != null &&
                system > 0
            ? (system: system, market: market)
            : null;
        if (_docked case final site? when site != previous) {
          _snapshots.remove(site);
          _projects.remove(site);
        }
      case 'Undocked' || 'SupercruiseEntry' || 'Shutdown':
        _docked = null;
      case 'ColonisationConstructionDepot' || 'ColonisationContribution':
        if (!record.replayed && !record.endsReplay) _enqueue(record);
    }
  }

  void _setCommander(final String? name) {
    if (_commander == name) return;
    if (_commander != null && !sameCommander(_commander, name)) _resetQueue();
    _commander = name;
    _report(RavenSyncResult.idle);
  }

  void _enqueue(final PlayerJournalEventRecord record) {
    final site = _docked;
    final commander = _commander;
    final key = _settings.ravenApiKey;
    if (site == null ||
        record.integer('MarketID') != site.market ||
        commander == null ||
        commander.isEmpty ||
        key == null ||
        !_live ||
        !_settings.ravenSync ||
        !ExternalAccess.allowed) {
      return;
    }

    final depot = record.event == 'ColonisationConstructionDepot';
    final body = depot ? _depot(record) : _receipt(record.rawJson);
    if (body == null) return;
    String? snapshot;
    if (depot) {
      snapshot = jsonEncode([
        body['commodities'],
        body['maxNeed'],
        record.rawJson['ConstructionProgress'],
        record.rawJson['ConstructionComplete'],
        record.rawJson['ConstructionFailed'],
      ]);
      _queue.removeWhere((old) => old.site == site && old.snapshot != null);
    } else {
      final receipt = jsonEncode([
        commander,
        site.market,
        record.timestamp.toIso8601String(),
        body,
      ]);
      if (!_seenReceipts.add(receipt)) return;
      if (_seenReceipts.length > 512) _seenReceipts.remove(_seenReceipts.first);
    }
    if (_queue.length >= 128) {
      _report(RavenSyncResult.failed);
      return;
    }
    _queue.addLast((
      site: site,
      commander: commander,
      key: key,
      body: body,
      snapshot: snapshot,
    ));
    _schedule();
  }

  static Map<String, Object?>? _depot(final PlayerJournalEventRecord record) {
    final json = record.rawJson;
    final resources = json['ResourcesRequired'];
    final complete = json['ConstructionComplete'];
    final failed = json['ConstructionFailed'];
    final progress = json['ConstructionProgress'];
    if (resources is! List ||
        complete is! bool ||
        failed is! bool ||
        progress is! num ||
        (resources.isEmpty && !complete && !failed)) {
      return null;
    }
    final needs = SplayTreeMap<String, int>();
    final reported = <Map<String, Object?>>[];
    var requiredTotal = 0;
    for (final resource in resources) {
      if (resource is! Map ||
          resource['Name'] is! String ||
          resource['RequiredAmount'] is! int ||
          resource['ProvidedAmount'] is! int) {
        return null;
      }
      final name = resource['Name'] as String;
      final symbol = commoditySymbol(name);
      final required = resource['RequiredAmount'] as int;
      final provided = resource['ProvidedAmount'] as int;
      if (symbol.isEmpty ||
          needs.containsKey(symbol) ||
          required < 0 ||
          provided < 0) {
        return null;
      }
      needs[symbol] = required > provided ? required - provided : 0;
      requiredTotal += required;
      reported.add({
        'Name': name,
        'RequiredAmount': required,
        'ProvidedAmount': provided,
      });
    }
    return {
      if (reported.isNotEmpty) 'commodities': needs,
      if (reported.isNotEmpty) 'maxNeed': requiredTotal,
      'colonisationConstructionDepot': {
        'timestamp': record.timestamp.toUtc().toIso8601String(),
        'event': record.event,
        'MarketID': record.integer('MarketID'),
        'ConstructionProgress': progress,
        'ConstructionComplete': complete,
        'ConstructionFailed': failed,
        'ResourcesRequired': reported,
      },
    };
  }

  static Map<String, int>? _receipt(final Map<String, dynamic> json) {
    final contributions = json['Contributions'];
    if (contributions is! List) return null;
    final receipt = SplayTreeMap<String, int>();
    for (final contribution in contributions) {
      if (contribution is! Map) continue;
      final name = contribution['Name'];
      final amount = contribution['Amount'];
      if (name is! String || amount is! int || amount <= 0) continue;
      final symbol = commoditySymbol(name);
      if (symbol.isNotEmpty) {
        receipt.update(symbol, (old) => old + amount, ifAbsent: () => amount);
      }
    }
    return receipt.isEmpty ? null : receipt;
  }

  void _schedule([final DateTime? until]) {
    if (_sending || _timer != null || _queue.isEmpty) return;
    final delay = until?.difference(DateTime.now()) ?? Duration.zero;
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(_flush());
    });
  }

  Future<void> _flush() async {
    final update = _queue.removeFirst();
    final generation = _generation;
    bool allowed() =>
        _journal != null &&
        generation == _generation &&
        ExternalAccess.allowed &&
        _settings.ravenSync &&
        _settings.ravenApiKey == update.key &&
        sameCommander(_commander, update.commander) &&
        _live;

    _sending = true;
    DateTime? retryAt;
    try {
      if (!allowed()) return;
      final snapshot = update.snapshot;
      if (snapshot != null && _snapshots[update.site] == snapshot) return;
      if (!await _verify(update.key, update.commander, allowed)) return;
      final project = await _project(
        update.site,
        allowed,
        fresh: snapshot != null,
      );
      if (project == null || project['complete'] == true) return;
      final id = project['buildId'];
      if (id is! String || id.isEmpty) return;
      if (snapshot != null) {
        final response = await _request(
          'PATCH',
          ['api', 'project', id],
          allowed,
          key: update.key,
          body: {
            'buildId': id,
            if (project['eTag'] case final String tag when tag.isNotEmpty)
              'eTag': tag,
            ...update.body,
          },
        );
        _projects.remove(update.site);
        _checkWrite(response);
        if (allowed()) _snapshots[update.site] = snapshot;
      } else {
        final response = await _request(
          'POST',
          ['api', 'project', id, 'contribute', update.commander.toLowerCase()],
          allowed,
          key: update.key,
          body: update.body,
        );
        _projects.remove(update.site);
        _checkWrite(response);
      }
      if (allowed()) _report(RavenSyncResult.sent);
    } on RateLimited catch (error) {
      if (allowed()) {
        if (update.snapshot == null ||
            !_queue.any(
              (next) => next.site == update.site && next.snapshot != null,
            )) {
          _queue.addFirst(update);
        }
        retryAt = error.until;
        _report(RavenSyncResult.waiting);
      }
    } on _SyncStopped {
      // The player turned uploads off or changed accounts while we waited.
    } on Object {
      if (allowed()) {
        debugPrint('E.D.N.A. Raven Colonial: a construction update failed');
        _report(RavenSyncResult.failed);
      }
    } finally {
      _sending = false;
      _schedule(retryAt);
    }
  }

  void _checkWrite(final http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 401 || response.statusCode == 403) {
      _verified = null;
    }
    throw http.ClientException(
      'Raven Colonial rejected an update (${response.statusCode})',
    );
  }

  Future<bool> _verify(
    final String key,
    final String commander,
    final bool Function() allowed,
  ) async {
    final known = _verified;
    if (known != null &&
        known.key == key &&
        known.until.isAfter(DateTime.now())) {
      return sameCommander(known.commander, commander);
    }
    final response = await _request(
      'GET',
      ['api', 'cmdr', ''],
      allowed,
      key: key,
    );
    if (![200, 401, 403, 404].contains(response.statusCode)) {
      throw http.ClientException('Raven Colonial is unavailable');
    }
    final data = response.statusCode == 200 ? jsonDecode(response.body) : null;
    final name = data is Map ? data['displayName'] : null;
    if (!allowed()) return false;
    _verified = (
      key: key,
      commander: name is String ? name : null,
      until: DateTime.now().add(const Duration(hours: 8)),
    );
    _report(RavenSyncResult.idle);
    return sameCommander(_verified?.commander, commander);
  }

  Future<Map<String, dynamic>?> _project(
    final _Site site,
    final bool Function() allowed, {
    required final bool fresh,
  }) async {
    final cached = _projects[site];
    if (cached != null &&
        cached.until.isAfter(DateTime.now()) &&
        (!fresh || cached.data == null)) {
      return cached.data;
    }
    final response = await _request('GET', [
      'api',
      'System',
      '${site.system}',
      '${site.market}',
    ], allowed);
    if (response.statusCode != 200 && response.statusCode != 404) {
      throw http.ClientException(
        'Raven Colonial project lookup failed (${response.statusCode})',
      );
    }
    final project = response.statusCode == 200
        ? jsonDecode(response.body) as Map<String, dynamic>
        : null;
    if (allowed()) {
      _projects[site] = (
        until: DateTime.now().add(const Duration(minutes: 5)),
        data: project,
      );
    }
    return project;
  }

  Future<http.Response> _request(
    final String method,
    final List<String> path,
    final bool Function() allowed, {
    final String? key,
    final Map<String, Object?>? body,
  }) async {
    await _limiter.acquire();
    if (!allowed()) throw const _SyncStopped();
    ExternalAccess.require('Raven Colonial');
    final uri = Uri(
      scheme: 'https',
      host: ravenColonialApiHost,
      pathSegments: path,
    );
    final abort = Completer<void>();
    final request =
        http.AbortableRequest(method, uri, abortTrigger: abort.future)
          ..followRedirects = false
          ..headers.addAll({
            'User-Agent': ednaUserAgent,
            'Accept': 'application/json',
            'rcc-key': ?key,
            if (body != null) 'Content-Type': 'application/json',
          });
    if (body != null) request.body = jsonEncode(body);
    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              abort.complete();
              throw TimeoutException('Raven Colonial did not respond');
            },
          );
    } on Object {
      _limiter.failed();
      ServiceHealth.instance.observe(uri.host, error: 'Request failed');
      rethrow;
    }
    ServiceHealth.instance.observe(uri.host, status: response.statusCode);
    final limited = _limiter.observe(response.statusCode, response.headers);
    if (!limited && response.statusCode >= 500) _limiter.failed();
    // A throttled request was refused. An interrupted or failed write might
    // already have been applied, so do not resend a delivery on those errors.
    if (response.statusCode == 429) {
      throw RateLimited(
        _limiter.service,
        _limiter.blockedUntil ?? DateTime.now(),
      );
    }
    return response;
  }

  void _report(final RavenSyncResult value) {
    result = value;
    notifyListeners();
  }
}

class _SyncStopped implements Exception {
  const _SyncStopped();
}
