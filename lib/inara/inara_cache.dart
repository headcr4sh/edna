import 'dart:io' show File;

import 'package:edna/network/response_cache.dart'
    show ResponseCache, ednaDataFile;

/// How long an answer of the Inara API is believed.
///
/// Inara asks applications to fetch as rarely as they can stand and its data
/// moves with the game, so this is the shortest time E.D.N.A. waits between two
/// questions about the same thing.
const Duration inaraCacheTtl = Duration(minutes: 10);

/// Where the file of `InaraCache` is looked for.
///
/// Variable so that tests point the cache at a directory of their own instead
/// of the one of the player, the way `frontierCacheFile` does it.
File Function() inaraCacheFile = ednaInaraCacheFile;

/// The file a player of this machine keeps their Inara answers in.
File ednaInaraCacheFile() => ednaDataFile('inara_cache.db');

/// What E.D.N.A. received from the Inara API, kept between runs in SQLite for
/// `inaraCacheTtl`.
///
/// Answers are stored under the event they were asked for, see
/// `InaraApi.query`, and are thrown away by `ResponseCache.clear` when the key
/// of the player is replaced.
class InaraCache extends ResponseCache {
  static final InaraCache _instance = InaraCache._internal();

  factory InaraCache() => _instance;

  InaraCache._internal()
    : super(
        // Read again on every request so that [inaraCacheFile] stays variable
        // for tests.
        file: () => inaraCacheFile(),
        maxAge: inaraCacheTtl,
      );
}
