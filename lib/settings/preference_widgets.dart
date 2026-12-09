import 'dart:async' show unawaited;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/help/third_party.dart' show ThirdPartyCredit;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/widgets/hud_navigation.dart';
import 'package:edna/widgets/hud_search.dart' show HudSearch;
import 'package:material_ui/material_ui.dart';

/// A category of the preferences: an entry of the rail (or of the tabs on
/// narrow screens) and the page it opens.
class PreferenceCategory {
  const PreferenceCategory({
    required this.id,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.explanation,
    this.credits = const [],
    this.build = _noPanels,
    this.body,
  });

  static List<Widget> _noPanels() => const [];

  /// Keys the entry: `prefs-<id>`.
  final String id;
  final IconData icon;
  final String title;

  /// One line below the title in the rail.
  final String subtitle;

  /// What the category is about, a few sentences on top of its page.
  final String explanation;

  /// Who provides the services the category configures.
  final List<ThirdPartyCredit> credits;

  /// The panels of the category.
  final List<Widget> Function() build;

  /// A page which fills the space below the explanation and scrolls itself,
  /// such as a list of log entries; in place of the panels of [build].
  final Widget Function()? body;
}

/// The preferences as a console of the cockpit: the categories on the left -
/// or, on narrow screens, as tabs on top - and the page of the chosen one.
class PreferenceConsole extends StatefulWidget {
  const PreferenceConsole({
    super.key,
    required this.categories,
    this.keyPrefix = 'prefs',
  });

  final List<PreferenceCategory> categories;

  /// Keys the entries `<keyPrefix>-<id>`, so that consoles can be told apart.
  final String keyPrefix;

  /// From this width the categories are listed beside the page.
  static const double railWidth = 720;

  @override
  State<PreferenceConsole> createState() => _PreferenceConsoleState();
}

class _PreferenceConsoleState extends State<PreferenceConsole> {
  String? _selected;

  PreferenceCategory get _current => widget.categories.firstWhere(
    (final c) => c.id == _selected,
    orElse: () => widget.categories.first,
  );

  void _select(final PreferenceCategory category) =>
      setState(() => _selected = category.id);

  @override
  Widget build(final BuildContext context) {
    final current = _current;
    final page = HoloReveal(
      key: ValueKey('${widget.keyPrefix}-page-${current.id}'),
      child: _CategoryPage(category: current, keyPrefix: widget.keyPrefix),
    );
    return LayoutBuilder(
      builder: (final context, final constraints) {
        if (constraints.maxWidth >= PreferenceConsole.railWidth) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 280,
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  children: [
                    for (final (i, c) in widget.categories.indexed)
                      HudNavTile(
                        key: ValueKey('${widget.keyPrefix}-${c.id}'),
                        index: i,
                        icon: c.icon,
                        title: c.title.toUpperCase(),
                        subtitle: c.subtitle,
                        selected: c.id == current.id,
                        onTap: () => _select(c),
                      ),
                  ],
                ),
              ),
              _LitEdge(),
              Expanded(child: page),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CategoryTabs(
              categories: widget.categories,
              keyPrefix: widget.keyPrefix,
              selected: current,
              onSelected: _select,
            ),
            Expanded(child: page),
          ],
        );
      },
    );
  }
}

/// The glowing line between the categories and the page.
class _LitEdge extends StatelessWidget {
  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    return Container(
      width: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: 0.1),
            accent.withValues(alpha: 0.8),
            accent.withValues(alpha: 0.1),
          ],
        ),
        boxShadow: HudFx.bloom(accent, strength: 0.4),
      ),
    );
  }
}

/// The categories on narrow screens: tabs along the top, as the panels of the
/// cockpit have them, scrolling sideways when they do not fit.
class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs({
    required this.categories,
    required this.keyPrefix,
    required this.selected,
    required this.onSelected,
  });

  final List<PreferenceCategory> categories;
  final String keyPrefix;
  final PreferenceCategory selected;
  final ValueChanged<PreferenceCategory> onSelected;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: accent.withValues(alpha: 0.6)),
        ),
      ),
      child: SizedBox(
        height: 56,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          children: [
            for (final c in categories)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _CategoryTab(
                  key: ValueKey('$keyPrefix-${c.id}'),
                  category: c,
                  selected: c.id == selected.id,
                  onTap: () => onSelected(c),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final PreferenceCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    final color = selected ? Colors.black : EdnaTheme.label;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? accent : HudSearch.fill,
        shape: HudCutBorder(
          cut: 6,
          side: BorderSide(color: selected ? accent : EdnaTheme.panelBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(category.icon, size: 18, color: color),
                const SizedBox(width: 8),
                Text(
                  category.title.toUpperCase(),
                  style: TextStyle(
                    fontFamily: EdnaTheme.fontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The page of a category: its title, what it is about, who to thank, and
/// its panels.
class _CategoryPage extends StatelessWidget {
  const _CategoryPage({required this.category, required this.keyPrefix});

  final PreferenceCategory category;
  final String keyPrefix;

  @override
  Widget build(final BuildContext context) {
    final body = category.body;
    if (body != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _header(),
            ),
          ),
          Expanded(child: body()),
        ],
      );
    }
    // A category holds a handful of panels: all of them are built, so that
    // everything in it can be found and scrolled to.
    return SingleChildScrollView(
      key: PageStorageKey('$keyPrefix-list-${category.id}'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [..._header(), ...category.build()],
      ),
    );
  }

  List<Widget> _header() {
    final accent = EdnaTheme.orange;
    return [
      Row(
        children: [
          Icon(
            category.icon,
            color: accent,
            size: 26,
            shadows: HudFx.textBloom(accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              category.title.toUpperCase(),
              style: TextStyle(
                fontFamily: EdnaTheme.fontFamily,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 3,
                color: accent,
                shadows: HudFx.textBloom(accent),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        category.explanation,
        style: TextStyle(
          fontFamily: EdnaTheme.fontFamily,
          fontSize: 13.5,
          height: 1.45,
          color: EdnaTheme.textMediumEmphasis,
        ),
      ),
      const SizedBox(height: 16),
      for (final credit in category.credits) CreditCard(credit: credit),
    ];
  }
}

/// Who provides a service E.D.N.A. uses, with a link to them.
class CreditCard extends StatelessWidget {
  const CreditCard({super.key, required this.credit});

  final ThirdPartyCredit credit;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    final url = Uri.parse(credit.url ?? '');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: accent.withValues(alpha: 0.06),
        shape: HudCutBorder(
          cut: 8,
          side: BorderSide(color: accent.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('credit-${url.host}'),
          onTap: () => unawaited(openLink(url)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Icon(Icons.handshake_outlined, color: accent, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Credits').toUpperCase(),
                        style: TextStyle(
                          fontFamily: EdnaTheme.fontFamily,
                          fontSize: 10,
                          letterSpacing: 2,
                          fontWeight: FontWeight.w700,
                          color: EdnaTheme.label,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        credit.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: EdnaTheme.textHighEmphasis,
                        ),
                      ),
                      Text(
                        tr('Provided by {author} - thank you!', {
                          'author': credit.author,
                        }),
                        style: TextStyle(fontSize: 12, color: EdnaTheme.label),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(url.host, style: TextStyle(fontSize: 12, color: accent)),
                const SizedBox(width: 4),
                Icon(Icons.open_in_new, size: 16, color: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A panel of preferences which belong together, with an optional [title]:
/// framed like the panels of the pages, the preferences separated by thin
/// lines.
class PreferenceGroup extends StatelessWidget {
  const PreferenceGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 14,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: accent,
                      boxShadow: HudFx.bloom(accent, strength: 0.6),
                    ),
                  ),
                  Text(
                    title!,
                    style: TextStyle(
                      fontFamily: EdnaTheme.fontFamily,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          Material(
            color: EdnaTheme.panelBg.withValues(alpha: 0.78),
            shape: EdnaTheme.panelShape(),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: EdnaTheme.panelBorder.withValues(alpha: 0.4),
                    ),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
