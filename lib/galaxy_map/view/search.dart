import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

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

  Future<List<GalaxyCompletion>> _options(final TextEditingValue value) async {
    final prefix = value.text.trim();
    if (prefix != _prefix) {
      _prefix = prefix;
      _pending = prefix.isEmpty ? null : _complete(prefix);
    }
    return await _pending ?? const [];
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
  Widget build(final BuildContext context) => Autocomplete<GalaxyCompletion>(
    optionsBuilder: _options,
    displayStringForOption: (hit) => hit.alias == null
        ? hit.system.name
        : '${hit.system.name} (${hit.alias})',
    onSelected: (hit) => widget.onSelected(hit.system),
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
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
  );
}
