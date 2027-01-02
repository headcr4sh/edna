import 'dart:async' show unawaited;

import 'package:edna/galaxy_map/galaxy_stars_stub.dart'
    if (dart.library.io) 'package:edna/galaxy_map/galaxy_stars_io.dart'
    show readResSightings, resSightingChanges;
import 'package:edna/mining/res_sightings.dart'
    show ResSighting, ResSightingTracker;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/status/session/session_part.dart';

/// The Resource Extraction Sites the journal told of, see
/// [ResSightingTracker]: what the journal import keeps in `galaxy.db` (its
/// `res` table, see `ResStore`) where the journal is read, and what this
/// session saw since; from the server on clients.
class ResPart extends SessionPart {
  ResPart(super.host);

  final _tracker = ResSightingTracker();
  Future<void>? _opening;

  List<ResSighting> get sightings => _block.value;
  final _block = SharedBlock<List<ResSighting>>(
    'resSightings',
    const [],
    (v) => [for (final s in v) s.toJson()],
    (json) => [
      if (json is List)
        for (final s in json) ?ResSighting.tryFromJson(s),
    ],
    isEmpty: (v) => v.isEmpty,
  );

  @override
  late final sections = [_block.section];

  @override
  Object? toCheckpoint() => _tracker.toJson();

  @override
  void resume(final Object? json) => _tracker.restore(json);

  bool apply(final Map<String, dynamic> json) {
    if (_tracker.apply(json).isEmpty) return false;
    host.publish(this, () => _block.update(_tracker.sightings));
    return true;
  }

  /// Reads those `galaxy.db` keeps, for the instance reading the journal:
  /// now, and whenever the journal import kept more.
  Future<void> open() => _opening ??= () async {
    Future<void> reload() async {
      _tracker.load(await readResSightings());
      _block.update(_tracker.sightings);
      host.notifyListeners();
    }

    resSightingChanges.addListener(() => unawaited(reload()));
    await reload();
  }();
}
