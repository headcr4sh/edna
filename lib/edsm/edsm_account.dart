import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonDecode;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart';
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;
import 'package:edna/edsm/edsm_client.dart';
import 'package:http/http.dart' as http;

/// The account of the player at EDSM, as far as E.D.N.A. uses it: the API key
/// configured in the preferences, and whether it belongs to the commander of
/// the journal.
///
/// EDSM keys belong to one commander. EDSM is asked whether the key fits the
/// commander the journal names (`api-commander-v1/get-credits` answers with
/// `msgnum` 100 only for a name and key which belong together); until it says
/// so, the key is not used and nothing about the player goes to EDSM, see
/// [apiKeyFor].
///
/// Only the instance which reads the journal checks; clients never see the
/// key.
class EdsmAccount with ChangeNotifier {
  EdsmAccount({
    final http.Client Function()? client,
    this._host = 'www.edsm.net',
  }) : _client = (() => EdsmClient((client ?? http.Client.new)()));

  static final EdsmAccount instance = EdsmAccount();

  final http.Client Function() _client;
  final String _host;

  SessionStorage? _session;
  EdnaAppSettings? _settings;

  CommanderMatch _state = CommanderMatch.notConfigured;

  /// Whether the configured key belongs to [commander].
  CommanderMatch get state => _state;

  /// The commander of the journal the [state] is about.
  String? get commander => _commander;
  String? _commander;

  /// The key and commander the [state] was found for: a change of either is
  /// checked again.
  ({String key, String name})? _checked;

  /// After EDSM could not be asked: not again before this, however often
  /// the session changes - every journal event would ask again otherwise.
  static const Duration retryAfter = Duration(minutes: 5);
  DateTime? _retryAt;
  Timer? _retryTimer;

  /// Follows the commander of [session] and the key of [settings].
  void start([final SessionStorage? session, final EdnaAppSettings? settings]) {
    stop();
    _session = session ?? SessionStorage();
    _settings = settings ?? EdnaAppSettings();
    _session!.addListener(_update);
    _settings!.addListener(_update);
    _update();
  }

  void stop() {
    _session?.removeListener(_update);
    _settings?.removeListener(_update);
    _session = null;
    _settings = null;
    _checked = null;
    _commander = null;
    _retryAt = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _set(CommanderMatch.notConfigured);
  }

  /// The key to ask EDSM about [name] with: only for the commander of the
  /// journal, and only once EDSM confirmed the key belongs to them.
  String? apiKeyFor(final String name) {
    final checked = _checked;
    return _state.allowsSharing &&
            checked != null &&
            sameCommander(checked.name, name)
        ? checked.key
        : null;
  }

  /// Whether data of the player may go to EDSM: the key is theirs.
  bool get mayShare => _state.allowsSharing;

  /// Checks the key again, e.g. after EDSM could not be reached.
  Future<void> recheck() async {
    _checked = null;
    _retryAt = null;
    await _verify();
  }

  void _update() => unawaited(_verify());

  Future<void> _verify() async {
    final key = _settings?.edsmApiKey ?? '';
    final name = _session?.commander?.name;
    _commander = name;
    if (key.isEmpty) {
      _checked = null;
      return _set(CommanderMatch.notConfigured);
    }
    if (name == null || name.isEmpty) {
      _checked = null;
      return _set(CommanderMatch.noCommander);
    }
    final checked = _checked;
    if (checked != null && checked.key == key && checked.name == name) {
      return;
    }
    if (!ExternalAccess.allowed) return;
    final retryAt = _retryAt;
    if (retryAt != null && DateTime.now().isBefore(retryAt)) return;
    _retryAt = null;
    _checked = (key: key, name: name);
    _set(CommanderMatch.checking);
    final result = await _ask(key, name);
    // The key or the commander changed meanwhile: that answer is stale.
    if (_checked?.key != key || _checked?.name != name) return;
    if (result == CommanderMatch.unavailable) {
      _checked = null;
      final blocked = edsmLimiter.blockedUntil;
      var at = DateTime.now().add(retryAfter);
      if (blocked != null && blocked.isAfter(at)) at = blocked;
      _retryAt = at;
      _retryTimer?.cancel();
      _retryTimer = Timer(at.difference(DateTime.now()), _update);
    }
    _set(result);
  }

  Future<CommanderMatch> _ask(final String key, final String name) async {
    final client = _client();
    try {
      final response = await client
          .get(
            Uri.https(_host, '/api-commander-v1/get-credits', {
              'commanderName': name,
              'apiKey': key,
            }),
            headers: {'User-Agent': ednaUserAgent},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw http.ClientException('EDSM answered ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      final msgnum = decoded is Map ? decoded['msgnum'] : null;
      // 100 is "OK"; 203 is "Commander name/API Key not found".
      if (msgnum == 100) return CommanderMatch.match;
      if (msgnum == 203) return CommanderMatch.mismatch;
      throw http.ClientException('EDSM answered msgnum $msgnum');
    } on Object catch (error) {
      debugPrint(
        'E.D.N.A. EDSM: the API key cannot be checked: ${redactError(error)}',
      );
      return CommanderMatch.unavailable;
    } finally {
      client.close();
    }
  }

  void _set(final CommanderMatch state) {
    if (state == _state) return;
    _state = state;
    notifyListeners();
  }
}
