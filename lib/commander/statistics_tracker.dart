import 'package:edna/player_state/state_table.dart' show StateTable;

/// The career statistics of the commander: by category and name, as the
/// journal calls them.
typedef CareerStatistics = Map<String, Map<String, Object>>;

/// Keeps the last `Statistics` event, which the game writes at every login.
class StatisticsTracker {
  static const tables = [
    StateTable('commander_statistic', {
      'category': 'category TEXT',
      'name': 'name TEXT',
      // Numbers stay numbers; a few statistics are names or dates.
      'value': 'value BLOB',
    }, index: 'position'),
  ];

  static const events = {'Statistics'};

  CareerStatistics? _statistics;
  CareerStatistics? get statistics => _statistics;

  void clear() => _statistics = null;

  bool apply(final Map<String, dynamic> json) {
    if (json['event'] != 'Statistics') return false;
    _statistics = fromJson(json);
    return true;
  }

  static CareerStatistics fromJson(final Map<dynamic, dynamic> json) => {
    for (final MapEntry(:key, :value) in json.entries)
      if (value is Map)
        '$key': {
          for (final entry in value.entries)
            if (entry.value is num || entry.value is String)
              '${entry.key}': entry.value as Object,
        },
  };

  List<Object?> toJson() => [
    for (final MapEntry(key: category, value: values)
        in (_statistics ?? const {}).entries)
      for (final MapEntry(key: name, :value) in values.entries)
        {'category': category, 'name': name, 'value': value},
  ];

  void restore(final Object? json) {
    _statistics = null;
    if (json is! List) return;
    for (final entry in json) {
      if (entry case {
        'category': final String category,
        'name': final String name,
        'value': final Object value,
      }) {
        ((_statistics ??= {})[category] ??= {})[name] = value;
      }
    }
  }
}
