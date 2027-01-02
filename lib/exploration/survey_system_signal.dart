import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/l10n/tr.dart';

/// A point of interest reported by the FSS for the system as a whole.
enum SystemSignalKind {
  stellarPhenomena('Notable stellar phenomena'),
  guardianBeacon('Guardian Beacon'),
  anomaly('Anomalous Signal'),
  titan('Titan'),
  listeningPost('Listening Post'),
  commsBeacon('Unregistered Comms Beacon'),
  touristBeacon('Tourist Beacon'),
  megaship('Megaship'),
  installation('Installation'),
  station('Station'),
  squadronCarrier('Squadron Carrier'),
  fleetCarrier('Fleet Carrier');

  const SystemSignalKind(this.label);

  /// English fallback and translation key for the signal's category.
  final String label;
}

/// A named system signal with no known association to a particular body.
final class SurveySystemSignal {
  const SurveySystemSignal({required this.id, required this.kind, this.name});

  /// The raw signal name or carrier callsign, unique within a kind and system.
  final String id;

  final SystemSignalKind kind;

  bool get isCarrier =>
      kind == SystemSignalKind.fleetCarrier ||
      kind == SystemSignalKind.squadronCarrier;

  bool get isFacility =>
      kind == SystemSignalKind.station || kind == SystemSignalKind.installation;

  bool listedInPanel(Set<String> stationNames) {
    if (isCarrier) return true;
    if (!isFacility) return false;
    // The FSS can still broadcast a depot's old name after completion.
    bool known(String label) =>
        stationNames.contains(label.toLowerCase()) ||
        stationNames.contains(
          ConstructionDepot.stripSitePrefix(label).toLowerCase(),
        );
    return known(id) || (name != null && known(name!));
  }

  /// The journal's display name, if different from the category itself.
  final String? name;

  String get label => tr(kind.label);

  static final _callsign = RegExp(r'(?:^|\s)([A-Z0-9]{3}-[A-Z0-9]{3})$');

  /// Older journals only flagged carriers as stations.
  static String? fleetCallsign(Map<String, dynamic> event) {
    final raw = event['SignalName'];
    final type = event['SignalType'];
    if (raw is! String ||
        !(type == 'FleetCarrier' ||
            type == null && event['IsStation'] == true)) {
      return null;
    }
    return _callsign.firstMatch(raw.trim())?.group(1);
  }

  bool get _callsignOnly =>
      kind == SystemSignalKind.fleetCarrier &&
      name == id &&
      _callsign.hasMatch(id);

  static final _squadronId = RegExp(r'\s*\|\s*([A-Z0-9]{4})$');
  static final _initial = RegExp(r'(^|[\s\p{Ps}\-])(\p{L})', unicode: true);

  /// Split the journal label for display without changing signal identity.
  ({String name, String? callsign}) get carrierLabel {
    final squadron = kind == SystemSignalKind.squadronCarrier;
    final pattern = squadron ? _squadronId : _callsign;
    final label = (name ?? id).trim();
    final suffix = pattern.firstMatch(label);
    final raw = label.substring(0, suffix?.start).trimRight();
    return (
      name: raw.toLowerCase().replaceAllMapped(
        _initial,
        (match) => match[0]!.toUpperCase(),
      ),
      callsign: (suffix ?? (squadron ? null : _callsign.firstMatch(id)))?.group(
        1,
      ),
    );
  }

  static String? displayName(Map<String, dynamic> event) {
    final localised = event['SignalName_Localised'];
    if (localised is String && localised.trim().isNotEmpty) {
      return localised.trim();
    }
    final raw = event['SignalName'];
    if (raw is! String || raw.trim().startsWith(r'$')) return null;
    return raw.trim();
  }

  /// Only some of the signals counted by the FSS are useful destinations.
  static SurveySystemSignal? _destination(
    String symbol,
    Map<String, dynamic> event,
  ) {
    final type = event['SignalType'];
    final callsign = fleetCallsign(event);
    final kind = switch (type) {
      'FleetCarrier' => SystemSignalKind.fleetCarrier,
      'SquadronCarrier' => SystemSignalKind.squadronCarrier,
      'Megaship' || 'StationMegaShip' => SystemSignalKind.megaship,
      'Installation' => SystemSignalKind.installation,
      'Outpost' => SystemSignalKind.station,
      'Titan' => SystemSignalKind.titan,
      'TouristBeacon' => SystemSignalKind.touristBeacon,
      final String t when t.startsWith('Station') => SystemSignalKind.station,
      _ when event['IsStation'] == true =>
        callsign != null
            ? SystemSignalKind.fleetCarrier
            : SystemSignalKind.station,
      'Codex' || 'Generic' || null => _namedPoint(symbol),
      _ => null,
    };
    if (kind == null) return null;
    final display = displayName(event);
    return SurveySystemSignal(
      id: kind == SystemSignalKind.fleetCarrier ? callsign ?? symbol : symbol,
      kind: kind,
      name: display?.toLowerCase() == kind.label.toLowerCase() ? null : display,
    );
  }

  static SystemSignalKind? _namedPoint(final String symbol) =>
      switch (symbol.toLowerCase()) {
        final String name when name.startsWith(r'$fixed_event_life_') =>
          SystemSignalKind.stellarPhenomena,
        final String name when name.startsWith(r'$listeningpost') =>
          SystemSignalKind.listeningPost,
        final String name when name.startsWith(r'$numberstation') =>
          SystemSignalKind.commsBeacon,
        'notable stellar phenomena' => SystemSignalKind.stellarPhenomena,
        'guardian beacon' => SystemSignalKind.guardianBeacon,
        'anomalous signal' => SystemSignalKind.anomaly,
        'listening post' => SystemSignalKind.listeningPost,
        'unregistered comms beacon' => SystemSignalKind.commsBeacon,
        _ => null,
      };

  Map<String, Object?> toJson() => {'id': id, 'kind': kind.name, 'name': ?name};

  static SurveySystemSignal? tryFromJson(final Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    final kind = SystemSignalKind.values.asNameMap()[json['kind']];
    if (kind == null) return null;
    return SurveySystemSignal(
      id: json['id'] as String,
      kind: kind,
      name: json['name'] is String ? json['name'] as String : null,
    );
  }
}

/// FSSSignalDiscovered observations for one visit. The destination list
/// groups similar sites, whereas the FSS counts each of those sites.
final class SurveySignalTracker {
  final _destinations = <(SystemSignalKind, String), SurveySystemSignal>{};
  final _missingNames = <String>{};
  final _named = <String>{};
  int _sites = 0;

  Iterable<SurveySystemSignal> get destinations => _destinations.values;
  int get count => _named.length + _sites;

  SurveySignalTracker();

  Map<String, Object?> toJson() => {
    'destinations': [for (final signal in destinations) signal.toJson()],
    'named': [..._named],
    'unnamed': [..._missingNames],
    'sites': _sites,
  };

  SurveySignalTracker.fromJson(final Object? json) {
    final saved = json! as Map;
    for (final s in saved['destinations'] as List) {
      final signal = SurveySystemSignal.tryFromJson(s)!;
      _destinations[(signal.kind, signal.id)] = signal;
    }
    _named.addAll((saved['named'] as List).cast());
    _missingNames.addAll((saved['unnamed'] as List).cast());
    _sites = saved['sites'] as int;
  }

  /// Fill only signals from this visit. A full label received while the
  /// lookup was in flight always takes precedence.
  Future<bool> resolveCarrierNames(
    Future<Map<String, String>> Function(List<String>) lookup,
  ) async {
    if (_missingNames.isEmpty) return false;
    final ids = _missingNames.toList();
    _missingNames.clear();
    final names = await lookup(ids);
    var changed = false;
    for (final id in ids) {
      const kind = SystemSignalKind.fleetCarrier;
      final key = (kind, id);
      if (_destinations[key]?._callsignOnly != true) continue;
      if (names[id] case final name?) {
        _destinations[key] = SurveySystemSignal(id: id, kind: kind, name: name);
        changed = true;
      }
    }
    return changed;
  }

  bool discover(Map<String, dynamic> event) {
    final raw = event['SignalName'];
    if (raw is! String ||
        raw.trim().isEmpty ||
        event['TimeRemaining'] != null ||
        event['SignalType'] == 'USS' ||
        event['USSType'] != null) {
      return false;
    }
    final symbol = raw.trim();
    final signal = SurveySystemSignal._destination(symbol, event);
    // Distinct phenomena and extraction sites can have identical journal
    // records down to the timestamp. Named objects can be reported again,
    // e.g. a carrier on system entry and once more during the FSS scan.
    final bool added;
    if (signal?.kind == SystemSignalKind.stellarPhenomena ||
        event['SignalType'] == 'ResourceExtraction') {
      _sites++;
      added = true;
    } else {
      added = _named.add(signal?.id ?? symbol);
    }
    if (signal == null) return added;
    final key = (signal.kind, signal.id);
    final previous = _destinations[key];
    if (signal._callsignOnly) {
      if (previous != null) return false;
      _missingNames.add(signal.id);
    } else if (signal.kind == SystemSignalKind.fleetCarrier) {
      _missingNames.remove(signal.id);
    }
    _destinations[key] = signal;
    return added || previous == null || previous.name != signal.name;
  }
}
