import 'package:edna/l10n/tr.dart';

/// How much an entry of the log matters.
enum LogLevel {
  debug,
  info,
  warning,
  error;

  static LogLevel byName(final String? name) =>
      values.firstWhere((final l) => l.name == name, orElse: () => info);
}

/// A stream of the log: what E.D.N.A. itself says, or what it asked one of
/// the services it talks to and what they answered.
enum LogStream {
  app,
  inara,
  edsm,
  eddn,
  spansh,
  frontier,
  galnet,
  intra,
  rescue,
  other;

  static LogStream byName(final String? name) =>
      values.firstWhere((final s) => s.name == name, orElse: () => other);

  /// The stream the requests to [host] are logged in.
  static LogStream ofHost(final String host) {
    final h = host.toLowerCase();
    bool at(final String domain) => h == domain || h.endsWith('.$domain');
    if (at('inara.cz')) return inara;
    if (at('edsm.net')) return edsm;
    if (at('edcd.io')) return eddn;
    if (at('spansh.co.uk')) return spansh;
    if (at('zaonce.net') && h.startsWith('cms.')) return galnet;
    if (at('frontierstore.net') || at('orerve.net') || at('zaonce.net')) {
      return frontier;
    }
    if (at('iniv.space')) return intra;
    if (at('fuelrats.com') || at('hullseals.space')) return rescue;
    return other;
  }

  String get label => switch (this) {
    app => tr('App logs'),
    inara => tr('Inara API'),
    edsm => tr('EDSM API'),
    eddn => 'EDDN',
    spansh => tr('Spansh API'),
    frontier => tr('Frontier API'),
    galnet => 'Galnet',
    intra => tr('I.N.T.R.A. API'),
    rescue => tr('Rescue groups'),
    other => tr('Other requests'),
  };
}

/// One entry of the log.
final class LogEntry {
  LogEntry({
    required this.stream,
    required this.level,
    required this.message,
    this.detail,
    final DateTime? at,
  }) : at = at ?? DateTime.now();

  final LogStream stream;
  final LogLevel level;
  final DateTime at;

  /// One line: what happened.
  final String message;

  /// More of it, e.g. headers and body of a request.
  final String? detail;

  /// The longest [message] kept; longer ones are cut.
  static const int maxMessage = 2 * 1024;

  /// The longest [detail] kept; longer ones are cut, so that no single entry
  /// can fill the log.
  static const int maxDetail = 64 * 1024;

  /// This entry with [message] and [detail] cut to their limits.
  LogEntry bounded() =>
      message.length <= maxMessage &&
          (detail == null || detail!.length <= maxDetail)
      ? this
      : LogEntry(
          stream: stream,
          level: level,
          at: at,
          message: cut(message, maxMessage),
          detail: detail == null ? null : cut(detail!, maxDetail),
        );

  /// [text] cut to [max] characters, saying how much was left out.
  static String cut(final String text, final int max) => text.length <= max
      ? text
      : '${text.substring(0, max)}… [${text.length - max} more characters]';

  /// This entry as JSON, for a client asking its server, see `DataKind.logs`.
  Map<String, Object?> toJson() => {
    'stream': stream.name,
    'level': level.name,
    'at': at.toUtc().toIso8601String(),
    'message': message,
    if (detail != null) 'detail': detail,
  };

  /// The entry [json] describes, `null` if it describes none.
  static LogEntry? fromJson(final Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final at = DateTime.tryParse('${json['at']}');
    final message = json['message'];
    if (at == null || message is! String) return null;
    return LogEntry(
      stream: LogStream.byName(json['stream'] as String?),
      level: LogLevel.byName(json['level'] as String?),
      at: at.toLocal(),
      message: message,
      detail: json['detail'] as String?,
    ).bounded();
  }

  /// Whether [query] is found in this entry, case ignored.
  bool matches(final String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return message.toLowerCase().contains(q) ||
        (detail?.toLowerCase().contains(q) ?? false);
  }
}
