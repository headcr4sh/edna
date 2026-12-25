/// What a feed entry is about; the player picks per category what they see,
/// see `FeedSettings`.
enum FeedCategory {
  combat,
  ship,
  docking,
  missions,
  crime,
  exploration,
  comms,
  commander,
  carrier,
  mining,
  factions,
  camera;

  bool get supportsToasts => this != docking;
}

/// How much a feed entry matters: it decides its colour.
enum FeedSeverity { info, success, warning, danger }

/// One notable event, see `FeedTracker`.
///
/// It holds no text: [kind] and [args] are turned into words where it is
/// shown (`feedText`), so that every device reads it in its own language.
final class FeedEntry {
  const FeedEntry({
    required this.id,
    required this.at,
    required this.kind,
    required this.category,
    required this.severity,
    this.args = const {},
  });

  /// Counts up on the server, see [FeedTracker]: a client shows a toast for
  /// entries above the last id it saw.
  final int id;

  /// When it happened, as the journal says.
  final DateTime at;

  /// What happened, e.g. `interdicted`; see `feedText`.
  final String kind;
  final FeedCategory category;
  final FeedSeverity severity;

  /// The details: names, amounts, ...
  final Map<String, Object?> args;

  bool get isConvertingScreenshot =>
      kind == 'screenshot' && args['converting'] == true;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'kind': kind,
    'category': category.name,
    'severity': severity.name,
    if (args.isNotEmpty) 'args': args,
  };

  static FeedEntry? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['id'] is! int ||
        json['kind'] is! String ||
        json['at'] is! String) {
      return null;
    }
    final at = DateTime.tryParse(json['at'] as String);
    final category = FeedCategory.values.asNameMap()[json['category']];
    final severity = FeedSeverity.values.asNameMap()[json['severity']];
    if (at == null || category == null || severity == null) return null;
    final args = json['args'];
    return FeedEntry(
      id: json['id'] as int,
      at: at,
      kind: json['kind'] as String,
      category: category,
      severity: severity,
      args: args is Map
          ? {for (final e in args.entries) '${e.key}': e.value}
          : const {},
    );
  }

  static List<FeedEntry> listFromJson(final Object? json) => [
    if (json is List)
      for (final e in json) ?tryFromJson(e),
  ];
}
