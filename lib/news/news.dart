import 'dart:ui' show Locale;

import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/protocol.dart' show DataKind;
import 'article.dart';

export 'package:edna/data/direct_fetchers.dart' show galnetUrl;

/// The latest Galnet articles. Servers fetch them from Galnet, clients from
/// their server; both keep them in SQLite, see [RemoteData].
Future<List<Article>> fetchGalnetNews(
  Locale locale, {
  int offset = 0,
  int limit = 12,
  RemoteData? data,
}) async {
  final decoded = await (data ?? RemoteData.instance).get(DataKind.galnet, {
    'language': locale.languageCode,
    if (locale.countryCode != null) 'country': locale.countryCode,
    'offset': offset,
    'limit': limit,
  });
  final items = decoded is Map ? (decoded['data'] as List<dynamic>?) ?? [] : [];
  return items.map((item) {
    final attrs = item['attributes'] as Map<String, dynamic>;
    final body = attrs['body'] as Map<String, dynamic>?;
    return Article(
      title: attrs['title'] as String? ?? 'No Title',
      date:
          attrs['field_galnet_date'] as String? ??
          attrs['created'] as String? ??
          '',
      content: body?['value'] as String? ?? attrs['body'] as String? ?? '',
    );
  }).toList();
}

/// What Frontier posts about Elite Dangerous.
enum FrontierFeed {
  /// Announcements, dev logs, new ships.
  news,

  /// The notes of the game updates: what changed, what was fixed.
  updates,
}

/// Where Frontier's news are on the web.
const eliteDangerousSite = 'https://www.elitedangerous.com';

/// The latest posts of [feed] on elitedangerous.com, newest first. Servers
/// fetch them from Frontier, clients from their server.
Future<List<Article>> fetchFrontierNews(
  Locale locale,
  FrontierFeed feed, {
  int offset = 0,
  int? limit,
  RemoteData? data,
}) async {
  final updates = feed == FrontierFeed.updates;
  final decoded = await (data ?? RemoteData.instance).get(
    DataKind.frontierNews,
    {
      'language': locale.languageCode,
      if (locale.countryCode != null) 'country': locale.countryCode,
      'feed': feed.name,
      'offset': offset,
      // Update notes are long: fewer at a time.
      'limit': limit ?? (updates ? 8 : 12),
    },
  );
  final items = decoded is Map ? (decoded['data'] as List<dynamic>?) ?? [] : [];
  String html(final Object? field) => switch (field) {
    {'value': final String value} => value,
    final String value => value,
    _ => '',
  };
  return [
    for (final item in items)
      if (item is Map && item['attributes'] is Map<String, dynamic>)
        _frontierArticle(
          item['attributes'] as Map<String, dynamic>,
          updates,
          html,
        ),
  ];
}

Article _frontierArticle(
  final Map<String, dynamic> a,
  final bool updates,
  final String Function(Object?) html,
) {
  final version = html(a['field_version']).trim();
  final slug = a['field_slug'] as String?;
  return Article(
    title: a['title'] as String? ?? '',
    date: a['published_at'] as String? ?? '',
    content: [
      html(a['body']),
      if (updates) ...[
        html(a['field_extended_body']),
        html(a['field_patch_notes']),
      ],
    ].where((final part) => part.trim().isNotEmpty).join('\n'),
    url: updates
        ? (version.isEmpty
              ? '$eliteDangerousSite/news/updates'
              : '$eliteDangerousSite/news/updates/${version.replaceAll('.', '-')}')
        : (slug == null || slug.isEmpty
              ? '$eliteDangerousSite/news'
              : '$eliteDangerousSite/news/$slug'),
    tag: updates
        ? (version.isEmpty ? null : version)
        : a['field_category'] as String?,
  );
}
