import 'dart:io' show File;

import 'package:edna/network/response_cache.dart'
    show ResponseCache, ednaDataFile;

/// How long an answer of the Frontier APIs is believed, and how often E.D.N.A.
/// asks Frontier again, see `FrontierAuth._refreshFrontierData`.
///
/// Frontier data moves slowly and Frontier asks applications to look at its
/// APIs as rarely as they can stand, so this is also the shortest interval
/// E.D.N.A. ever refreshes something at.
const Duration frontierCacheTtl = Duration(minutes: 30);

/// Where the file of [FrontierCache] is looked for.
///
/// Variable so that tests point the cache at a directory of their own instead
/// of the one of the player, the way `currentPlatformIsDesktop` does it.
File Function() frontierCacheFile = ednaFrontierCacheFile;

/// The file a player of this machine keeps their Frontier answers in.
File ednaFrontierCacheFile() => ednaDataFile('frontier_cache.db');

/// What E.D.N.A. received from the Frontier APIs, kept between runs in SQLite.
///
/// Every answer is stored under the address it was asked at and believed for
/// [frontierCacheTtl], see `ResponseCache.read`. Nothing of it survives the
/// login it belongs to: `ResponseCache.clear` runs whenever the player logs out
/// or the login runs out, see `FrontierAuth._saveSession`.
///
/// ```dart
/// final cache = FrontierCache();
/// final profile = await cache.read('https://companion.orerve.net/profile');
/// ```
class FrontierCache extends ResponseCache {
  static final FrontierCache _instance = FrontierCache._internal();

  factory FrontierCache() => _instance;

  FrontierCache._internal()
    : super(
        // Read again on every request so that [frontierCacheFile] stays
        // variable for tests.
        file: () => frontierCacheFile(),
        maxAge: frontierCacheTtl,
        // The table the answers of players already have, see `ResponseCache`.
        table: 'frontier_response',
      );

  /// Every address this cache holds an answer for, fresh or not - what is
  /// worth asking Frontier about again, see `FrontierAuth._refreshFrontierData`.
  Future<List<String>> urls() => keys();
}
