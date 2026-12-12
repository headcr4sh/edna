import 'dart:io' show File;

import 'package:edna/help/podcasts.dart';
import 'package:edna/l10n/tr.dart' show translations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final json = File(podcastsAsset).readAsStringSync();
  final podcasts = EdnaPodcast.listFromJson(json);

  test('every podcast of the asset is complete', () {
    expect(podcasts, hasLength(RegExp('"website"').allMatches(json).length));
    expect(podcasts.map((p) => p.name), contains('Lave Radio'));
    for (final p in podcasts) {
      if (p.logo case final logo?) {
        expect(File(logo).existsSync(), isTrue, reason: p.name);
      }
      for (final language in translations.keys) {
        expect(p.about[language], isNotNull, reason: '${p.name} $language');
      }
      expect(p.language, matches(RegExp(r'^[a-z]{2}$')), reason: p.name);
      for (final url in [p.website, ...p.links.values]) {
        expect(Uri.parse(url).scheme, 'https', reason: '${p.name}: $url');
      }
    }
  });

  testWidgets('a podcast shows its language, the website first', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PodcastsSection(podcasts: Future.value(json)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('In English'),
      findsNWidgets(podcasts.where((p) => p.language == 'en').length),
    );
    final links = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('podcast-link-'),
    );
    expect(
      (tester.widget(links.first).key! as ValueKey<String>).value,
      'podcast-link-https://laveradio.com',
    );
    expect(
      links,
      findsNWidgets(podcasts.fold(0, (n, p) => n + 1 + p.links.length)),
    );

    // Ended podcasts come last, under their own heading, each marked.
    final ended = podcasts.where((p) => p.ended != null).toList();
    expect(ended, isNotEmpty);
    final heading = tester
        .getTopLeft(find.byKey(const ValueKey('links-podcasts-ended')))
        .dy;
    for (final p in podcasts) {
      final y = tester.getTopLeft(find.byKey(ValueKey('podcast-${p.name}'))).dy;
      expect(y > heading, p.ended != null, reason: p.name);
      expect(
        find.byKey(ValueKey('podcast-ended-${p.name}')),
        p.ended == null ? findsNothing : findsOneWidget,
      );
    }
  });
}
