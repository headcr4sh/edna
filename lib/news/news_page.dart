import 'package:edna/community/community_goals_panel.dart'
    show SessionCommunityGoals;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'article.dart';
import 'news.dart' as galnet;
import 'package:edna/l10n/tr.dart';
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

  Widget _news(final BuildContext context) {
    return FutureBuilder<List<Article>>(
      future: _newsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return EliteSpinner(
            message: tr('Receiving Galnet transmission...').toUpperCase(),
          );
        } else if (snapshot.hasError) {
          return Center(
            child: Text(
              tr('Galnet signal error: {error}', {'error': snapshot.error}),
              style: TextStyle(color: EdnaTheme.danger),
            ),
          );
        } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Text(
              tr('No Galnet dispatches found.').toUpperCase(),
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
                          builder: (context) =>
                              ArticleDetailPage(article: article),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14.0),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: EdnaTheme.orange.withValues(alpha: 0.1),
                              border: Border.all(color: EdnaTheme.darkOrange),
                            ),
                            child: Icon(
                              Icons.newspaper,
                              color: EdnaTheme.orange,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  article.date.toUpperCase(),
                                  style: TextStyle(
                                    color: EdnaTheme.darkOrange,
                                    fontSize: 10,
                                    letterSpacing: 1.2,
                                    fontWeight: FontWeight.bold,
                                  ),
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

class ArticleDetailPage extends StatelessWidget {
  final Article article;

  const ArticleDetailPage({super.key, required this.article});

  String _cleanContent(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>'), '\n')
        .replaceAll(RegExp(r'</?(p|div)[^>]*>'), '\n\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&#039;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Galnet transmission').toUpperCase()),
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
                  Text(
                    tr('Station dispatch • {date}', {
                      'date': article.date,
                    }).toUpperCase(),
                    style: TextStyle(
                      color: EdnaTheme.darkOrange,
                      fontSize: 11,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Divider(color: EdnaTheme.panelBorder, height: 20),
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
              Text(
                _cleanContent(article.content),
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
