import 'dart:async' show unawaited;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/dates.dart' show formatDate;
import 'package:edna/community/community_goals_panel.dart'
    show SessionCommunityGoals;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'article.dart';
import 'news.dart' as galnet;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/remote_image.dart';
import 'package:edna/network/remote_image_provider.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';

class GalnetNewsPage extends StatefulWidget {
  const GalnetNewsPage({super.key});

  @override
  State<GalnetNewsPage> createState() => _GalnetNewsPageState();
}

/// Today in the game: the game is set 1286 years after our time.
String ingameDate([DateTime? now]) {
  final today = (now ?? DateTime.now()).toUtc();
  final date = DateTime.utc(today.year + 1286, today.month, today.day);
  return DateFormat.yMMMMd(TrLocale.language).format(date);
}

/// The day an article was published, as real date: Galnet dates articles with
/// the date of the game ("08 DEC 3312"), or with a timestamp.
DateTime? articleDay(final String date) {
  final iso = DateTime.tryParse(date);
  if (iso != null) return DateTime.utc(iso.year, iso.month, iso.day);
  final m = RegExp(
    r'^(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})$',
  ).firstMatch(date.trim());
  if (m == null) return null;
  const months = [
    'jan', 'feb', 'mar', 'apr', 'may', 'jun',
    'jul', 'aug', 'sep', 'oct', 'nov', 'dec', //
  ];
  final month = months.indexOf(m.group(2)!.toLowerCase());
  if (month < 0) return null;
  return DateTime.utc(
    int.parse(m.group(3)!) - 1286,
    month + 1,
    int.parse(m.group(1)!),
  );
}

/// Days since the newest of [articles] was published, if that is known.
int? daysSinceLatest(final List<Article> articles, [final DateTime? now]) {
  DateTime? latest;
  for (final a in articles) {
    final day = articleDay(a.date);
    if (day != null && (latest == null || day.isAfter(latest))) latest = day;
  }
  if (latest == null) return null;
  final t = (now ?? DateTime.now()).toUtc();
  final days = DateTime.utc(t.year, t.month, t.day).difference(latest).inDays;
  return days < 0 ? 0 : days;
}

/// Days since the last article, for the app bar; set when the news arrive.
final ValueNotifier<int?> daysSinceLastArticle = ValueNotifier<int?>(null);

class _GalnetNewsPageState extends State<GalnetNewsPage> {
  late Future<List<Article>> _newsFuture;

  @override
  void initState() {
    super.initState();
    final locale = Locale(TrLocale.language);
    _newsFuture = galnet.fetchGalnetNews(locale).then((articles) {
      daysSinceLastArticle.value = daysSinceLatest(articles);
      return articles;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      // The community goals the player joined fit with the news.
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: SessionCommunityGoals(),
      ),
      Expanded(child: _news(context)),
    ],
  );

  Widget _news(final BuildContext context) => ArticleList(
    articles: _newsFuture,
    loading: tr('Loading Galnet...'),
    failed: (error) => tr('Could not load Galnet: {error}', {'error': error}),
    empty: tr('No Galnet dispatches found.'),
    icon: Icons.newspaper,
    source: 'Galnet',
    heading: tr('Galnet transmission'),
  );
}

/// Articles, newest first; each opens in an [ArticleDetailPage].
class ArticleList extends StatelessWidget {
  const ArticleList({
    super.key,
    required this.articles,
    required this.loading,
    required this.failed,
    required this.empty,
    required this.icon,
    this.iconOf,
    required this.source,
    required this.heading,
    this.tagLabel,
  });

  final Future<List<Article>> articles;
  final String loading;
  final String Function(Object? error) failed;
  final String empty;
  final IconData icon;

  /// The icon of one article, where they differ; else [icon].
  final IconData Function(Article article)? iconOf;

  /// Who wrote the articles, e.g. `Galnet`, shown on each.
  final String source;

  /// The title of the page of one article.
  final String heading;

  /// What [Article.tag] is shown as; as it is if `null`.
  final String Function(String tag)? tagLabel;

  @override
  Widget build(final BuildContext context) {
    return FutureBuilder<List<Article>>(
      future: articles,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return EliteSpinner(message: loading.toUpperCase());
        } else if (snapshot.hasError) {
          return Center(
            child: Text(
              failed(snapshot.error),
              style: TextStyle(color: EdnaTheme.danger),
            ),
          );
        } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Text(
              empty.toUpperCase(),
              style: TextStyle(color: EdnaTheme.orange),
            ),
          );
        }

        final articles = snapshot.data!;
        return Container(
          color: EdnaTheme.bgBlack,
          child: ListView.separated(
            padding: const EdgeInsets.all(16.0),
            itemCount: articles.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final article = articles[index];
              final tag = article.tag;
              return Container(
                decoration: BoxDecoration(
                  color: EdnaTheme.panelBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: EdnaTheme.panelBorder, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 6,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ArticleDetailPage(
                            article: article,
                            source: source,
                            heading: heading,
                          ),
                        ),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // The newest only: the list stays easy to scan.
                        if (article.image case final image? when index == 0)
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3),
                            ),
                            child: ArticleImage(image),
                          ),
                        Padding(
                          padding: const EdgeInsets.all(14.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: EdnaTheme.orange.withValues(
                                    alpha: 0.1,
                                  ),
                                  border: Border.all(
                                    color: EdnaTheme.darkOrange,
                                  ),
                                ),
                                child: Icon(
                                  iconOf?.call(article) ?? icon,
                                  color: EdnaTheme.orange,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          articleDate(
                                            article.date,
                                          ).toUpperCase(),
                                          style: TextStyle(
                                            color: EdnaTheme.darkOrange,
                                            fontSize: 10,
                                            letterSpacing: 1.2,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        if (tag != null) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              border: Border.all(
                                                color: EdnaTheme.darkOrange,
                                              ),
                                            ),
                                            child: Text(
                                              (tagLabel?.call(tag) ?? tag)
                                                  .toUpperCase(),
                                              style: TextStyle(
                                                color: EdnaTheme.orange,
                                                fontSize: 10,
                                                letterSpacing: 1.2,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      article.title,
                                      style: const TextStyle(
                                        color: EdnaTheme.textHighEmphasis,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                color: EdnaTheme.orange,
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// The picture of an article, as wide as it is given; nothing where it
/// cannot be had. Galnet's are all 1088 × 288.
class ArticleImage extends StatelessWidget {
  const ArticleImage(this.image, {super.key});

  final RemoteImage image;

  @override
  Widget build(final BuildContext context) => Image(
    image: remoteImageProvider(image),
    fit: BoxFit.cover,
    gaplessPlayback: true,
    // The space is kept while it loads, so the list does not jump.
    frameBuilder: (_, final child, _, _) =>
        AspectRatio(aspectRatio: 1088 / 288, child: child),
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}

/// [date] as the player reads it: a timestamp as day, see [formatDate]; a
/// date of the game ("08 DEC 3312") as it is.
String articleDate(final String date) {
  final t = DateTime.tryParse(date);
  return t == null ? date : formatDate(t);
}

/// The text of the HTML of an article: paragraphs, headings and list items
/// on lines of their own.
String articleText(final String html) => html
    .replaceAll(RegExp(r'<br\s*/?>'), '\n')
    .replaceAll(RegExp(r'<li[^>]*>'), '\n• ')
    .replaceAll(RegExp(r'</?(p|div|h[1-6]|ul|ol)[^>]*>'), '\n\n')
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&#039;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&')
    .replaceAll(RegExp(r'[ \t]+\n'), '\n')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

class ArticleDetailPage extends StatelessWidget {
  final Article article;

  /// Who wrote it, e.g. `Galnet`.
  final String source;

  /// The title of the page.
  final String? heading;

  const ArticleDetailPage({
    super.key,
    required this.article,
    this.source = 'Galnet',
    this.heading,
  });

  @override
  Widget build(BuildContext context) {
    final url = article.url;
    return Scaffold(
      appBar: AppBar(
        title: Text((heading ?? tr('Galnet transmission')).toUpperCase()),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Container(
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: EdnaTheme.panelBg,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: EdnaTheme.panelBorder, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.satellite_alt, color: EdnaTheme.orange, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$source • ${articleDate(article.date)}'.toUpperCase(),
                      style: TextStyle(
                        color: EdnaTheme.darkOrange,
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (url != null)
                    TextButton.icon(
                      key: const ValueKey('article-open'),
                      onPressed: () => unawaited(openLink(Uri.parse(url))),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text(Uri.parse(url).host),
                    ),
                ],
              ),
              Divider(color: EdnaTheme.panelBorder, height: 20),
              if (article.image case final image?) ...[
                ArticleImage(image),
                const SizedBox(height: 16),
              ],
              Text(
                article.title.toUpperCase(),
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 16),
              SelectableText(
                articleText(article.content),
                style: const TextStyle(
                  color: EdnaTheme.textHighEmphasis,
                  fontSize: 14,
                  height: 1.6,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
