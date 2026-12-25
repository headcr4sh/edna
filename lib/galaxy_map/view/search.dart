import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

/// One navigation action for a search hit.
final class _SearchOption {
  _SearchOption(this.hit);

  final GalaxyCompletion hit;

  String get label => hit.alias == null || hit.alias == hit.system.name
      ? hit.system.name
      : '${hit.system.name} (${hit.alias})';
}

/// Shared catalogue search and return to the commander's system.
class SystemSearchBar extends StatelessWidget {
  const SystemSearchBar({
    super.key,
    required this.catalogue,
    this.bookmarks = const [],
    required this.onSelected,
    required this.onCurrent,
    this.following = false,
  });

  static const width = 416.0;
  final GalaxyStars catalogue;
  final List<Bookmark> bookmarks;
  final ValueChanged<GalaxySystem> onSelected;
  final VoidCallback? onCurrent;
  final bool following;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Row(
      spacing: 8,
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .94),
          shape: const HudBorder(),
          child: IconButton(
            tooltip: tr('Current system'),
            icon: Icon(
              Icons.my_location,
              color: onCurrent == null
                  ? null
                  : following
                  ? Colors.white
                  : EdnaTheme.orange,
            ),
            isSelected: following,
            onPressed: onCurrent,
          ),
        ),
        Expanded(
          child: GalaxySearch(
            catalogue: catalogue,
            bookmarks: bookmarks,
            onSelected: onSelected,
          ),
        ),
      ],
    ),
  );
}

class GalaxySearch extends StatefulWidget {
  const GalaxySearch({
    super.key,
    required this.catalogue,
    this.bookmarks = const [],
    required this.onSelected,
  });

  final GalaxyStars catalogue;
  final List<Bookmark> bookmarks;
  final ValueChanged<GalaxySystem> onSelected;

  @override
  State<GalaxySearch> createState() => _GalaxySearchState();
}

class _GalaxySearchState extends State<GalaxySearch> {
  String _prefix = '';
  Future<List<GalaxyCompletion>>? _pending;
  final _choices = <GalaxyCompletion, _SearchOption>{};

  Future<Iterable<_SearchOption>> _options(final TextEditingValue value) async {
    final prefix = value.text.trim();
    if (prefix != _prefix) {
      _prefix = prefix;
      _choices.clear();
      _pending = prefix.isEmpty ? null : _complete(prefix);
    }
    final hits = await _pending ?? const [];
    // Autocomplete reuses this iterable when the field regains focus and
    // ignores its last selected option. Keep each row stable until chosen,
    // then offer a fresh action for the same system on the next visit.
    return hits.map((hit) => _choices[hit] ??= _SearchOption(hit));
  }

  Future<List<GalaxyCompletion>> _complete(final String prefix) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted || prefix != _prefix) return const [];
    try {
      final catalogue = widget.catalogue;
      final query = prefix.toLowerCase();
      final aliases = <String, Set<String>>{};
      for (final bookmark in widget.bookmarks) {
        for (final alias in [bookmark.customName, bookmark.comment]) {
          if (alias != null && alias.toLowerCase().contains(query)) {
            (aliases[bookmark.systemAddress] ??= {}).add(alias);
          }
        }
      }
      final hits = await catalogue.complete(prefix);
      if (aliases.isEmpty || !mounted || prefix != _prefix) return hits;
      final systems = {
        for (final hit in hits) hit.system.addressKey: hit.system,
      };
      final missing = aliases.keys.where((id) => !systems.containsKey(id));
      for (final star in await catalogue.byAddresses(missing)) {
        systems[star.addressKey] = star;
      }
      return [
        for (final entry in aliases.entries)
          if (systems[entry.key] case final system?)
            for (final alias in entry.value) (system: system, alias: alias),
        for (final hit in hits)
          if (!aliases.containsKey(hit.system.addressKey)) hit,
      ];
    } catch (error, stack) {
      app.log('Galaxy search unavailable', error: error, stackTrace: stack);
      return const [];
    }
  }

  @override
  Widget build(final BuildContext context) => Autocomplete<_SearchOption>(
    optionsBuilder: _options,
    displayStringForOption: (option) => option.label,
    onSelected: (option) {
      _choices.remove(option.hit);
      // Moving the caret in the completed name isn't a new catalogue query.
      _prefix = option.label;
      _pending = Future.value([option.hit]);
      widget.onSelected(option.hit.system);
    },
    fieldViewBuilder: (context, controller, focus, submit) => Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: controller,
        focusNode: focus,
        textInputAction: TextInputAction.search,
        onEditingComplete: () {},
        onSubmitted: (value) async {
          await _pending;
          if (mounted && focus.hasFocus && controller.text == value) submit();
        },
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: const Icon(Icons.search),
          hintText: tr('Search systems'),
          filled: true,
          fillColor: Theme.of(
            context,
          ).colorScheme.surface.withValues(alpha: 0.94),
          border: HudInputBorder(borderSide: EdnaTheme.frameSide()),
        ),
      ),
    ),
  );
}
