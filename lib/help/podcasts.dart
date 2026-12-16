import 'dart:async' show unawaited;
import 'dart:convert' show jsonDecode;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/texts.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart' show HudBorder;
import 'package:edna/widgets/hud_section.dart' show HudSectionHeading;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// Where the podcasts are kept: data, not code; see doc/podcasts.md.
const podcastsAsset = 'assets/podcasts/podcasts.json';

/// A podcast about Elite Dangerous, as [podcastsAsset] lists it.
final class EdnaPodcast {
  const EdnaPodcast({
    required this.name,
    required this.language,
    required this.about,
    required this.website,
    this.logo,
    this.links = const {},
    this.ended,
  });

  final String name;

  /// The language it is spoken in, e.g. `en`.
  final String language;

  /// What it is, by language code; `en` is always there.
  final Map<String, String> about;

  /// Its own website, offered first.
  final String website;

  /// The asset of its logo, if there is one.
  final String? logo;

  /// Where else to listen, by the name of the service, e.g. `Spotify`.
  final Map<String, String> links;

  /// When the last episode came out (`2021-07`), if the podcast has ended.
  final String? ended;

  static EdnaPodcast? tryFromJson(final Object? j) {
    if (j is! Map ||
        j['name'] is! String ||
        j['language'] is! String ||
        j['website'] is! String ||
        (j['ended'] != null &&
            (j['ended'] is! String ||
                !RegExp(r'^\d{4}(-\d{2})?$').hasMatch(j['ended'] as String)))) {
      return null;
    }
    final about = textsFromJson(j['about']);
    if (about['en'] == null) return null;
    return EdnaPodcast(
      name: j['name'] as String,
      language: j['language'] as String,
      about: about,
      website: j['website'] as String,
      logo: j['logo'] is String ? j['logo'] as String : null,
      links: textsFromJson(j['links']),
      ended: j['ended'] as String?,
    );
  }

  /// The podcasts of [json], the text of [podcastsAsset].
  static List<EdnaPodcast> listFromJson(final String json) {
    final list = (jsonDecode(json) as Map)['podcasts'];
    return [
      if (list is List)
        for (final p in list) ?EdnaPodcast.tryFromJson(p),
    ];
  }
}

/// The name of the language [code] in the language of the app.
String languageName(final String code) => switch (code) {
  'en' => tr('English'),
  'de' => tr('German'),
  'fr' => tr('French'),
  'es' => tr('Spanish'),
  'ru' => tr('Russian'),
  'pt' => tr('Portuguese'),
  'it' => tr('Italian'),
  _ => code.toUpperCase(),
};

/// The podcasts, under a heading: a section of the links.
class PodcastsSection extends StatefulWidget {
  const PodcastsSection({super.key, this.podcasts});

  /// The text of [podcastsAsset], for tests; else read from the asset.
  final Future<String>? podcasts;

  @override
  State<PodcastsSection> createState() => _PodcastsSectionState();
}

class _PodcastsSectionState extends State<PodcastsSection> {
  late final Future<List<EdnaPodcast>> _podcasts =
      (widget.podcasts ?? rootBundle.loadString(podcastsAsset)).then(
        EdnaPodcast.listFromJson,
      );

  @override
  Widget build(final BuildContext context) => FutureBuilder(
    future: _podcasts,
    builder: (final context, final snapshot) {
      final podcasts = snapshot.data ?? const <EdnaPodcast>[];
      final ended = [
        for (final p in podcasts)
          if (p.ended != null) p,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HudSectionHeading(
            key: const ValueKey('links-podcasts'),
            icon: Icons.podcasts,
            title: tr('Podcasts'),
            intro: tr(
              'Shows about Elite Dangerous, made by players. Each says which '
              'language it is in.',
            ),
          ),
          for (final p in podcasts)
            if (p.ended == null) _PodcastTile(podcast: p),
          if (ended.isNotEmpty) ...[
            const SizedBox(height: 12),
            HudSectionHeading(
              key: const ValueKey('links-podcasts-ended'),
              icon: Icons.history,
              title: tr('Ended podcasts'),
              intro: tr(
                'These shows make no new episodes. The old ones can still be '
                'heard.',
              ),
            ),
            for (final p in ended) _PodcastTile(podcast: p),
          ],
          Text(
            tr('Logos and descriptions from the podcasts\' own pages.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      );
    },
  );
}

class _PodcastTile extends StatelessWidget {
  const _PodcastTile({required this.podcast});

  final EdnaPodcast podcast;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    final p = podcast;
    final logo = p.logo;
    Widget link(final String label, final String url, final IconData icon) =>
        TextButton.icon(
          key: ValueKey('podcast-link-$url'),
          onPressed: () => unawaited(openLink(Uri.parse(url))),
          icon: Icon(icon, size: 16),
          label: Text(label),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        key: ValueKey('podcast-${p.name}'),
        color: accent.withValues(alpha: 0.05),
        shape: HudBorder(side: EdnaTheme.frameSide()),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 64,
                child: logo == null
                    ? Icon(Icons.podcasts, size: 48, color: accent)
                    : Image.asset(
                        logo,
                        semanticLabel: tr('Logo of {name}', {'name': p.name}),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: EdnaTheme.textHighEmphasis,
                            ),
                          ),
                        ),
                        if (p.ended case final ended?)
                          Container(
                            key: ValueKey('podcast-ended-${p.name}'),
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              border: EdnaTheme.frame(color: EdnaTheme.label),
                            ),
                            child: Text(
                              tr('Ended {date}', {'date': ended}),
                              style: TextStyle(
                                fontSize: EdnaTheme.fontSmall,
                                color: EdnaTheme.label,
                              ),
                            ),
                          ),
                        Container(
                          key: ValueKey('podcast-language-${p.name}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            border: EdnaTheme.frame(color: accent),
                          ),
                          child: Text(
                            tr('In {language}', {
                              'language': languageName(p.language),
                            }),
                            style: TextStyle(
                              fontSize: EdnaTheme.fontSmall,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(inAppLanguage(p.about)!),
                    Wrap(
                      spacing: 4,
                      children: [
                        link(
                          Uri.parse(p.website).host,
                          p.website,
                          Icons.language,
                        ),
                        for (final MapEntry(key: name, value: url)
                            in p.links.entries)
                          link(
                            name,
                            url,
                            name == 'YouTube'
                                ? Icons.smart_display_outlined
                                : Icons.headphones_outlined,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
