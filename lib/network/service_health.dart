import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart' show ChangeNotifier;

/// The services E.D.N.A. asks, as far as [ServiceHealth] tells them apart.
enum ExternalService {
  capi,
  frontierLogin,
  edServerStatus,
  galnet,
  spansh,
  edsm,
  inara,
  eddn,
  intra,
  ravenColonial,
  edcas,
  rescue;

  /// The service at [host]; `null` for hosts which are not followed.
  static ExternalService? ofHost(final String host) {
    final h = host.toLowerCase();
    bool at(final String domain) => h == domain || h.endsWith('.$domain');
    if (h.endsWith('companion.orerve.net')) return capi;
    if (h == 'ed-server-status.orerve.net') return edServerStatus;
    if (at('frontierstore.net')) return frontierLogin;
    if (h == 'cms.zaonce.net') return galnet;
    if (at('spansh.co.uk')) return spansh;
    if (at('edsm.net')) return edsm;
    if (at('inara.cz')) return inara;
    if (at('edcd.io')) return eddn;
    if (at('iniv.space')) return intra;
    if (at('ravencolonial.com') || at('ravencolonial.net')) {
      return ravenColonial;
    }
    if (at('edcas.de')) return edcas;
    if (at('fuelrats.com') || at('hullseals.space')) return rescue;
    return null;
  }

  /// Frontier's own services: they belong with the game servers.
  bool get isFrontier =>
      this == capi ||
      this == frontierLogin ||
      this == edServerStatus ||
      this == galnet;

  String get label => switch (this) {
    capi => tr('Frontier Companion API'),
    frontierLogin => tr('Frontier login'),
    edServerStatus => tr('Elite Dangerous server status'),
    galnet => 'Galnet',
    spansh => 'Spansh',
    edsm => 'EDSM',
    inara => 'Inara',
    eddn => 'EDDN',
    intra => 'I.N.T.R.A.',
    ravenColonial => 'Raven Colonial',
    edcas => 'EDCAS',
    rescue => tr('Rescue groups'),
  };
}

/// Why a service does not answer, and since when.
typedef ServiceTrouble = ({DateTime since, String reason});

/// Which external services do not answer at the moment: not reachable (a
/// failed name lookup, a refused connection), or failing on their side
/// (HTTP 5xx, 418 for maintenance). It tells the player which faults are
/// probably not E.D.N.A.'s.
///
/// The server learns it from every request it sends (see `LoggingClient`);
/// clients are told by their server (the `serviceHealth` state section).
class ServiceHealth with ChangeNotifier {
  ServiceHealth();

  static final ServiceHealth instance = ServiceHealth();

  final Map<ExternalService, ServiceTrouble> _troubles = {};

  /// The services which do not answer, in the order of [ExternalService].
  Map<ExternalService, ServiceTrouble> get troubles => {
    for (final s in ExternalService.values) s: ?_troubles[s],
  };

  ServiceTrouble? troubleOf(final ExternalService service) =>
      _troubles[service];

  /// Takes the answer of [host]: an HTTP [status], or the [error] of a
  /// request which got none.
  void observe(final String host, {final int? status, final String? error}) {
    final service = ExternalService.ofHost(host);
    if (service == null) return;
    final failed =
        error != null || status == null || status >= 500 || status == 418;
    if (!failed) {
      if (_troubles.remove(service) != null) notifyListeners();
      return;
    }
    final reason = error != null
        ? _short(error)
        : status == 418
        ? tr('Maintenance (HTTP 418)')
        : 'HTTP $status';
    final before = _troubles[service];
    if (before?.reason == reason) return;
    _troubles[service] = (
      since: before?.since ?? DateTime.now(),
      reason: reason,
    );
    notifyListeners();
  }

  /// The first line of [error], cut short.
  static String _short(final String error) {
    final line = error.split('\n').first.trim();
    return line.length <= 120 ? line : '${line.substring(0, 119)}…';
  }

  Object? toJson() => _troubles.isEmpty
      ? null
      : {
          for (final e in troubles.entries)
            e.key.name: {
              'since': e.value.since.toUtc().toIso8601String(),
              'reason': e.value.reason,
            },
        };

  /// Takes over what the server tells; `null` if all answer.
  void applyJson(final Object? json) {
    final next = <ExternalService, ServiceTrouble>{};
    if (json is Map) {
      for (final s in ExternalService.values) {
        final t = json[s.name];
        if (t is! Map) continue;
        final since = DateTime.tryParse('${t['since']}');
        if (since == null || t['reason'] is! String) continue;
        next[s] = (since: since.toLocal(), reason: t['reason'] as String);
      }
    }
    if (_same(next)) return;
    _troubles
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  bool _same(final Map<ExternalService, ServiceTrouble> other) =>
      other.length == _troubles.length &&
      other.entries.every((e) => _troubles[e.key] == e.value);

  /// Forgets everything, for tests.
  void clear() {
    if (_troubles.isEmpty) return;
    _troubles.clear();
    notifyListeners();
  }
}
