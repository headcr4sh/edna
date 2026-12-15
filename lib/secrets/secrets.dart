import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/secrets/secret_store.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier, kIsWeb;

/// The secrets of this instance - the Frontier login, the API keys of EDSM
/// and Inara, the MCP token, the private key it pairs with - kept in the
/// credential store of the operating system ([systemSecretStore]), never in
/// plain text.
///
/// Each owner [load]s its secrets once, before it needs them; from then on
/// they are read at once with `[]` and written with [write], which updates
/// them here at once and in the credential store in the background, one after
/// the other.
///
/// Where no credential store can be reached, a secret is kept for this run
/// only. Plain text is never written.
class Secrets extends ChangeNotifier {
  Secrets({final SecretStore? store}) : _store = store ?? systemSecretStore();

  static Secrets instance = Secrets();

  final SecretStore _store;
  final Map<String, String> _values = {};
  final Set<String> _loaded = {};

  /// The writes, one after the other: an older value must never overwrite a
  /// newer one, e.g. a Frontier refresh token, replaced with every renewal.
  /// `null` until the first: a future made here would belong to the zone
  /// which made this store, and widget tests wait for theirs only.
  Future<void>? _writes;

  bool _unavailable = false;

  /// Whether no credential store could be reached: secrets set in this run
  /// are lost when it ends.
  bool get unavailable => _unavailable;

  /// Reads [keys] from the credential store. Keys loaded before are skipped.
  Future<void> load(final Iterable<String> keys) async {
    await saved;
    for (final key in keys) {
      if (!_loaded.add(key) || _unavailable) continue;
      try {
        final kept = await _store.read(key);
        if (kept != null) _values[key] = kept;
      } on Object catch (error) {
        _fallBack(error);
      }
    }
  }

  /// The secret kept under [key], `null` if there is none or it was not
  /// [load]ed.
  String? operator [](final String key) => _values[key];

  /// Keeps [value] under [key], or forgets it if it is `null` or empty.
  Future<void> write(final String key, final String? value) {
    final v = value == null || value.isEmpty ? null : value;
    _loaded.add(key);
    if (_values[key] == v) return saved;
    if (v == null) {
      _values.remove(key);
    } else {
      _values[key] = v;
    }
    notifyListeners();
    return _writes = saved.then((_) async {
      if (_unavailable) return;
      try {
        if (v == null) {
          await _store.delete(key);
        } else {
          await _store.write(key, v);
        }
      } on Object catch (error) {
        _fallBack(error);
      }
    });
  }

  /// Done once every [write] so far is.
  Future<void> get saved => _writes ?? Future<void>.value();

  /// No credential store: told once in the log - and in the preferences, see
  /// [unavailable]. Browsers have none by design and keep no secrets.
  void _fallBack(final Object error) {
    if (_unavailable) return;
    _unavailable = true;
    notifyListeners();
    if (kIsWeb) return;
    app.log(
      'No credential store of the system can be reached ($error). Logins, '
      'API keys and tokens are kept for this run only, never in plain text.',
      name: 'Secrets',
      level: 900,
    );
  }
}
