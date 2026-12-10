import 'package:edna/l10n/tr.dart';
import 'package:edna/news/article.dart';
import 'package:edna/news/news.dart';
import 'package:edna/news/news_page.dart' show ArticleList;
import 'package:material_ui/material_ui.dart';

/// What Frontier posts about Elite Dangerous on elitedangerous.com: the news
/// and dev logs and the notes of the game updates, in one list, newest first.
class FrontierNewsPage extends StatefulWidget {
  const FrontierNewsPage({super.key, this.fetch = fetchFrontierNews});

  /// Where the posts come from; for tests.
  final Future<List<Article>> Function(Locale locale, FrontierFeed feed) fetch;

  @override
  State<FrontierNewsPage> createState() => _FrontierNewsPageState();
}

class _FrontierNewsPageState extends State<FrontierNewsPage> {
  /// The update notes among the posts, told apart by their icon.
  final Set<Article> _updates = Set.identity();

  late final Future<List<Article>> _posts = _fetch();

  Future<List<Article>> _fetch() async {
    final locale = Locale(TrLocale.language);
    final [news, updates] = await Future.wait([
      widget.fetch(locale, FrontierFeed.news),
      widget.fetch(locale, FrontierFeed.updates),
    ]);
    _updates.addAll(updates);
    DateTime when(final Article a) =>
        DateTime.tryParse(a.date) ?? DateTime.utc(0);
    return [...news, ...updates]
      ..sort((final a, final b) => when(b).compareTo(when(a)));
  }

  @override
  Widget build(final BuildContext context) => ArticleList(
    articles: _posts,
    loading: tr('Loading the news of Frontier...'),
    failed: (error) =>
        tr('Could not load the news of Frontier: {error}', {'error': error}),
    empty: tr('No news from Frontier found.'),
    icon: Icons.campaign_outlined,
    iconOf: (final a) => _updates.contains(a)
        ? Icons.system_update_alt
        : Icons.campaign_outlined,
    source: 'Frontier Developments',
    heading: tr('News from Frontier'),
    tagLabel: _category,
  );
}

/// The category Frontier files a post under, as the player reads it; the
/// version of update notes as it is.
String _category(final String category) => switch (category) {
  'news' => tr('News'),
  'community' => tr('Community'),
  'dlc' => tr('Store'),
  'competition' => tr('Competition'),
  _ => category,
};
