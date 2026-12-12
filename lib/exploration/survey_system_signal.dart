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

  /// The journal's display name, if different from the category itself.
  final String? name;

  String get label => tr(kind.label);

  static final _callsign = RegExp(r'(?:^|\s)([A-Z0-9]{3}-[A-Z0-9]{3})$');

  /// Keeps useful destinations and unusual signals from a discovery event.
  static SurveySystemSignal? fromDiscovery(final Map<String, dynamic> event) {
    final raw = event['SignalName'];
    if (raw is! String ||
        raw.trim().isEmpty ||
        event['TimeRemaining'] != null) {
      return null;
    }
    final symbol = raw.trim();
    final type = event['SignalType'];
    final callsign = _callsign.firstMatch(symbol)?.group(1);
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
        type == null && callsign != null
            ? SystemSignalKind.fleetCarrier
            : SystemSignalKind.station,
      'Codex' || 'Generic' || null => _namedPoint(symbol),
      _ => null,
    };
    if (kind == null) return null;
    final localised = event['SignalName_Localised'];
    final display = localised is String && localised.trim().isNotEmpty
        ? localised.trim()
        : symbol.startsWith(r'$')
        ? null
        : symbol;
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
