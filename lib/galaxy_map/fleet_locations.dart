/// One last confirmed fleet location. Coordinates always come from galaxy.db.
final class FleetLocation {
  const FleetLocation({
    required this.system,
    required this.label,
    this.address,
    this.station,
    this.carrier = false,
  });

  final String system;
  final String? address;
  final String label;
  final String? station;
  final bool carrier;

  Map<String, Object?> toJson() => {
    'system': system,
    'label': label,
    'address': ?address,
    'station': ?station,
    if (carrier) 'carrier': true,
  };

  static List<FleetLocation> listFromJson(final Object? json) => [
    if (json is List)
      for (final item in json)
        if (item case {
          'system': final String system,
          'label': final String label,
        })
          FleetLocation(
            system: system,
            label: label,
            address: _text(item['address']),
            station: _text(item['station']),
            carrier: item['carrier'] == true,
          ),
  ];
}

String? _text(final Object? value) =>
    value is String && value.isNotEmpty ? value : null;
