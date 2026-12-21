import 'package:flutter/foundation.dart' show ChangeNotifier;

/// Browsers import nothing from Frontier: their server does, see
/// `visited_stars.dart`. Settings show the import only where the journal is
/// read.
class FrontierVisitedStars with ChangeNotifier {
  factory FrontierVisitedStars() => _instance;
  FrontierVisitedStars._();
  static final FrontierVisitedStars _instance = FrontierVisitedStars._();

  final ({String fid, DateTime at, int systems, int newSystems})? last = null;
  final DateTime? requestedAt = null;
  final DateTime? checkedAt = null;
  final DateTime? nextImport = null;
  final String? problem = null;
  final bool busy = false;
  final bool canImport = false;

  Future<void> load() async {}
  Future<void> start() async {}
}
