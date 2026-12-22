import 'dart:async' show Completer;

import 'package:edna/news/article.dart';
import 'package:edna/news/news_page.dart' show ArticleList;
import 'package:edna/widgets/elite_spinner.dart' show EliteSpinner;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget list(
    final String source,
    final Future<List<Article>> Function({required bool keptFirst}) fetch,
  ) => MaterialApp(
    home: Scaffold(
      body: ArticleList(
        key: UniqueKey(),
        fetch: fetch,
        loading: 'Loading',
        failed: (error) => 'Failed',
        empty: 'Empty',
        icon: Icons.newspaper,
        source: source,
        heading: 'Heading',
      ),
    ),
  );
  List<Article> articles(final String title) => [
    Article(title: title, date: '2026-12-10', content: ''),
  ];

  testWidgets('kept articles show while newer ones are asked for, and at once '
      'when opened again', (tester) async {
    var internet = Completer<List<Article>>();
    Future<List<Article>> fetch({required final bool keptFirst}) async =>
        keptFirst ? articles('Old') : await internet.future;

    await tester.pumpWidget(list('A', fetch));
    expect(find.byType(EliteSpinner), findsNothing);
    await tester.pump();
    expect(find.text('Old'), findsOneWidget);
    internet.complete(articles('New'));
    await tester.pump();
    await tester.pump();
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Old'), findsNothing);

    // Opened again: there in the very first frame, and still there when
    // the source fails.
    internet = Completer();
    await tester.pumpWidget(list('A', fetch));
    expect(find.text('New'), findsOneWidget);
    internet.completeError('offline');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('New'), findsOneWidget);
    expect(find.byType(EliteSpinner), findsNothing);
  });

  testWidgets('the spinner shows only when there is something to wait for', (
    tester,
  ) async {
    final internet = Completer<List<Article>>();
    await tester.pumpWidget(
      list('B', ({required keptFirst}) => internet.future),
    );
    expect(find.byType(EliteSpinner), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EliteSpinner), findsOneWidget);
    internet.completeError('offline');
    await tester.pump();
    await tester.pump();
    expect(find.text('Failed'), findsOneWidget);
  });
}
