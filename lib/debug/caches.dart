import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/edsm/edsm_api.dart' show EdsmCache;
import 'package:edna/frontier/frontier_cache.dart' show FrontierCache;
import 'package:edna/inara/inara_api.dart' show InaraApi;
import 'package:edna/inara/inara_cache.dart' show InaraCache;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/remote_images.dart' show RemoteImages;
import 'package:edna/network/response_cache.dart' show CacheUsage;
import 'package:edna/news/news_page.dart' show ArticleList;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/painting.dart' show PaintingBinding;

/// One cache of E.D.N.A.: what can be fetched again, never data of the
/// player.
class AppCache {
  const AppCache({
    required this.id,
    required this.name,
    required this.holds,
    required this.usage,
    required this.clear,
  });

  final String id;
  final String name;

  /// What is kept in it.
  final String holds;

  final Future<CacheUsage> Function() usage;

  /// Empties it, and forgets what was refused or failed. The pauses of a
  /// `RateLimiter` are left alone: a service asked for them.
  final Future<void> Function() clear;
}

/// The caches of this device. Browsers keep answers in memory only.
List<AppCache> appCaches() => [
  AppCache(
    id: 'data',
    name: tr('Internet data'),
    holds: tr('News, commanders, stations, routes'),
    usage: RemoteData.instance.usage,
    clear: () {
      ArticleList.forget();
      return RemoteData.instance.clear();
    },
  ),
  if (!kIsWeb) ...[
    AppCache(
      id: 'edsm',
      name: 'EDSM',
      holds: tr('Systems, bodies, stations, markets'),
      usage: () => EdsmCache().usage(),
      clear: () => EdsmCache().clear(unused: true),
    ),
    AppCache(
      id: 'inara',
      name: 'Inara',
      holds: tr('Answers about API keys and profiles'),
      usage: () => InaraCache().usage(),
      clear: () {
        InaraApi.forgetRefusals();
        return InaraCache().clear(unused: true);
      },
    ),
    AppCache(
      id: 'frontier',
      name: 'Frontier',
      holds: tr('Answers of the Companion API'),
      usage: () => FrontierCache().usage(),
      clear: () => FrontierCache().clear(unused: true),
    ),
    AppCache(
      id: 'images',
      name: tr('Images'),
      holds: tr('News pictures, logos, profile pictures'),
      usage: () => RemoteImages.instance.usage(),
      clear: () {
        PaintingBinding.instance.imageCache
          ..clear()
          ..clearLiveImages();
        return RemoteImages.instance.clear();
      },
    ),
  ],
];
