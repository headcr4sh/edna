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
