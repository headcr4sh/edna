import 'package:edna/data/direct_fetchers.dart' show frontierNewsUrlFor;
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/news/article.dart';
import 'package:edna/news/frontier_news_page.dart';
import 'package:edna/news/news.dart';
import 'package:edna/news/news_page.dart' show articleText;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the addresses ask for Elite Dangerous only', () {
    final news = Uri.parse(frontierNewsUrlFor('de', null));
    expect(news.path, '/de-DE/jsonapi/node/news_article');
    expect(news.queryParameters, contains('filter[field_site.id]'));
    final updates = Uri.parse(frontierNewsUrlFor('en', 'GB', feed: 'updates'));
    expect(updates.path, '/en-GB/jsonapi/node/game_update');
    expect(updates.queryParameters, contains('filter[field_game.id]'));
    expect(updates.query, contains('field_patch_notes'));
  });

  test('posts and update notes become articles with their links', () async {
    final asked = <Map<String, Object?>>[];
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async {
        expect(kind, DataKind.frontierNews);
        asked.add(params);
        return params['feed'] == 'updates'
            ? {
                'data': [
                  {
                    'attributes': {
                      'title': 'Elite Dangerous - 4.4.1.1 Update Notes',
                      'published_at': '2026-09-03T10:00:00+00:00',
                      'body': {'value': '<p>Greetings Commanders,</p>'},
                      'field_extended_body': null,
                      'field_patch_notes': {
                        'value':
                            '<h2>Bug Fixes:</h2><ul><li>Fixed it</li></ul>',
                      },
                      'field_version': {'value': '4.4.1.1'},
                    },
                  },
                ],
              }
            : {
                'data': [
                  {
                    'attributes': {
                      'title': 'Elite Dangerous: November Dev Log 2026',
                      'published_at': '2026-11-26T12:00:00+00:00',
                      'body': {'value': '<p>Hello</p>'},
                      'field_category': 'community',
                      'field_slug': 'november-dev-log',
                    },
                  },
                ],
              };
      },
    );
    final news = await fetchFrontierNews(
      const Locale('en'),
      FrontierFeed.news,
      data: data,
    );
    expect(
      news.single.url,
      'https://www.elitedangerous.com/news/november-dev-log',
    );
    expect(news.single.tag, 'community');

    final updates = await fetchFrontierNews(
      const Locale('en'),
      FrontierFeed.updates,
      data: data,
    );
    final notes = updates.single;
    expect(notes.url, 'https://www.elitedangerous.com/news/updates/4-4-1-1');
    expect(notes.tag, '4.4.1.1');
    expect(
      articleText(notes.content),
      'Greetings Commanders,\n\nBug Fixes:\n\n• Fixed it',
    );
    expect(asked.map((p) => p['feed']), ['news', 'updates']);
  });

  testWidgets('the page shows news and update notes in one list', (
    tester,
  ) async {
    final asked = <FrontierFeed>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FrontierNewsPage(
            fetch: (locale, feed, {keptFirst = false}) async {
              asked.add(feed);
              return feed == FrontierFeed.news
                  ? [
                      Article(
                        title: 'November Dev Log',
                        date: '2026-11-26T12:00:00+00:00',
                        content: '<p>Text</p>',
                        tag: 'dlc',
                      ),
                    ]
                  : [
                      Article(
                        title: '4.5.0.0 Update Notes',
                        date: '2026-12-09T10:00:00+00:00',
                        content: '<p>Notes</p>',
                        tag: '4.5.0.0',
                      ),
                    ];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked.toSet(), FrontierFeed.values.toSet());
    // Newest first, each with the icon of its kind.
    final notes = tester.getTopLeft(find.text('4.5.0.0 Update Notes')).dy;
    final log = tester.getTopLeft(find.text('November Dev Log')).dy;
    expect(notes, lessThan(log));
    expect(find.byIcon(Icons.system_update_alt), findsOneWidget);
    expect(find.byIcon(Icons.campaign_outlined), findsOneWidget);
    expect(find.text('STORE'), findsOneWidget);
    expect(find.text('4.5.0.0'), findsOneWidget);

    await tester.tap(find.text('4.5.0.0 Update Notes'));
    await tester.pumpAndSettle();
    expect(find.text('Notes'), findsOneWidget);
  });
}
