import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

/// One navigation action for a search hit.
final class _SearchOption {
  _SearchOption(this.hit);

  final GalaxyCompletion hit;

  String get label =>
      hit.alias == null ? hit.system.name : '${hit.system.name} (${hit.alias})';
}

class GalaxySearch extends StatefulWidget {
  const GalaxySearch({
    super.key,
    required this.catalogue,
    required this.onSelected,
  });

  final GalaxyStars catalogue;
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
      return await widget.catalogue.complete(prefix);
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
