import 'dart:io' show Directory, File;
import 'dart:ui' show Locale;

import 'package:edna/data/remote_data.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/network/response_cache.dart';
import 'package:edna/news/news.dart';
import 'package:flutter_test/flutter_test.dart';

/// Galnet and Frontier's news are kept in SQLite: asked again within their
/// time, the source is not asked; when it cannot be reached, the answer kept
/// last is shown.
void main() {
  late Directory directory;
  late ResponseCache cache;
  var fail = false;
  final asked = <DataKind>[];

  RemoteData data() => RemoteData(
    cache: cache,
    direct: (kind, params) async {
      asked.add(kind);
      if (fail) throw Exception('offline');
      return {
        'data': [
          {
            'attributes': {
              'title': 'News of ${kind.name}',
              'created': '2026-12-10',
              'body': {'value': '<p>text</p>'},
              'field_galnet_image':
                  'NewsImageTouristStation,PowerAvatarNewsImage7',
            },
          },
        ],
      };
    },
  );

  setUp(() {
    directory = Directory.systemTemp.createTempSync('edna_news_cache_test');
    cache = ResponseCache(
      file: () => File('${directory.path}/remote_data.db'),
      maxAge: const Duration(days: 30),
      keepFor: const Duration(days: 30),
      table: 'remote_data',
    );
    asked.clear();
    fail = false;
    ExternalAccess.allowed = true;
  });

  tearDown(() async {
    await cache.close();
    directory.deleteSync(recursive: true);
  });

  test('Galnet is fetched once and then read from SQLite', () async {
    const en = Locale('en');
    expect(
      (await fetchGalnetNews(en, data: data())).single.title,
      'News of galnet',
    );
    // A new RemoteData - as after a restart - over the same file.
    expect(
      (await fetchGalnetNews(en, data: data())).single.title,
      'News of galnet',
    );
    expect(asked, [DataKind.galnet]);
    // The first image Galnet names is the picture of the article.
    expect(
      (await fetchGalnetNews(en, data: data())).single.image,
      galnetImage('NewsImageTouristStation'),
    );

    // Another language is another question.
    await fetchGalnetNews(const Locale('de'), data: data());
    expect(asked, [DataKind.galnet, DataKind.galnet]);
  });

  test('Frontier news and update notes are kept apart', () async {
    const en = Locale('en');
    await fetchFrontierNews(en, FrontierFeed.news, data: data());
    await fetchFrontierNews(en, FrontierFeed.updates, data: data());
    await fetchFrontierNews(en, FrontierFeed.news, data: data());
    await fetchFrontierNews(en, FrontierFeed.updates, data: data());
    expect(asked, [DataKind.frontierNews, DataKind.frontierNews]);
  });

  test(
    'the answer kept last is shown when the source cannot be reached',
    () async {
      const en = Locale('en');
      await fetchGalnetNews(en, data: data());
      // Older than the 15 minutes Galnet is believed, and the source is gone.
      final old = ResponseCache(
        file: () => File('${directory.path}/remote_data.db'),
        maxAge: const Duration(days: 30),
        keepFor: const Duration(days: 30),
        table: 'remote_data',
        clock: () => DateTime.now().add(const Duration(hours: 1)),
      );
      await cache.close();
      cache = old;
      fail = true;
      expect(
        (await fetchGalnetNews(en, data: data())).single.title,
        'News of galnet',
      );
      expect(asked, [DataKind.galnet, DataKind.galnet]);
    },
  );
}
