import 'package:edna/app_settings.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/materials/material_catalogue.dart';
import 'package:edna/materials/material_tracker.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The raw, manufactured and encoded materials of the ship, with the grade
/// and a bar against the cap of that grade.
class MaterialsPage extends StatelessWidget {
  const MaterialsPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    final settings = EdnaAppSettings();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, settings]),
        builder: (final context, _) => session.isLoading
            ? const EliteSpinner(size: 80)
            : MaterialsView(
                stacks: session.shipMaterials,
                sort: MaterialSort.byName(settings.materialsSort),
                onSort: (sort) => settings.materialsSort = sort.name,
              ),
      ),
    );
  }
}

/// The name of [stack] in the language of the app.
String materialTitle(final MaterialStack stack) {
  if (TrLocale.language == 'de') {
    // Without a German name in the catalogue, the journal's own name is in
    // the language of the game - German, more likely than not.
    return stack.info?.german ?? stack.localised ?? stack.title;
  }
  return stack.title;
}

/// How the materials list is ordered.
enum MaterialSort {
  /// Highest grade first, then by name.
  grade,
  name,

  /// Fullest first, against the cap of the grade.
  fill;

  static MaterialSort byName(final String? name) => values.firstWhere(
    (s) => s.name == name,
    orElse: () => MaterialSort.grade,
  );

  String get label => switch (this) {
    grade => tr('Grade'),
    name => tr('Name'),
    fill => tr('Fill level'),
  };
}

/// How full [stack] is, 0 to 1; `null` without a known cap.
double? materialFill(final MaterialStack stack) {
  final cap = stack.cap;
  return cap == null ? null : stack.count / cap;
}

/// [stacks] in the order of [sort]. Materials without a known grade (and so
/// without a cap) come last when sorting by grade or fill level.
List<MaterialStack> sortMaterials(
  final Iterable<MaterialStack> stacks,
  final MaterialSort sort,
) {
  int byName(final MaterialStack a, final MaterialStack b) =>
      materialTitle(a).toLowerCase().compareTo(materialTitle(b).toLowerCase());
  return stacks.toList()..sort((a, b) {
    final c = switch (sort) {
      MaterialSort.name => 0,
      MaterialSort.grade => (b.grade ?? 0).compareTo(a.grade ?? 0),
      MaterialSort.fill => (materialFill(b) ?? -1).compareTo(
        materialFill(a) ?? -1,
      ),
    };
    return c != 0 ? c : byName(a, b);
  });
}

/// [stacks] in three tabs with a search field and a choice of order.
class MaterialsView extends StatefulWidget {
  const MaterialsView({
    super.key,
    required this.stacks,
    this.sort = MaterialSort.grade,
    this.onSort,
  });

  final List<MaterialStack> stacks;

  /// The order to start with.
  final MaterialSort sort;

  /// Told when the player picks another order, to keep it.
  final void Function(MaterialSort sort)? onSort;

  @override
  State<MaterialsView> createState() => _MaterialsViewState();
}

class _MaterialsViewState extends State<MaterialsView> {
  final _search = TextEditingController();
  late MaterialSort _sort = widget.sort;

  @override
  void didUpdateWidget(final MaterialsView old) {
    super.didUpdateWidget(old);
    if (old.sort != widget.sort) _sort = widget.sort;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _categoryTitle(final MaterialCategory c) => switch (c) {
    MaterialCategory.raw => tr('Raw'),
    MaterialCategory.manufactured => tr('Manufactured'),
    MaterialCategory.encoded => tr('Encoded'),
  };

  @override
  Widget build(final BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    return DefaultTabController(
      length: MaterialCategory.values.length,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('materials-search'),
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: tr('Search materials'),
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<MaterialSort>(
                  key: const ValueKey('materials-sort'),
                  tooltip: tr('Sort by'),
                  initialValue: _sort,
                  onSelected: (sort) {
                    setState(() => _sort = sort);
                    widget.onSort?.call(sort);
                  },
                  itemBuilder: (context) => [
                    for (final s in MaterialSort.values)
                      CheckedPopupMenuItem(
                        key: ValueKey('materials-sort-${s.name}'),
                        value: s,
                        checked: s == _sort,
                        child: Text(s.label),
                      ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sort),
                        const SizedBox(width: 4),
                        Text(_sort.label),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          TabBar(
            tabs: [
              for (final c in MaterialCategory.values)
                Tab(
                  key: ValueKey('materials-tab-${c.name}'),
                  text: _categoryTitle(c),
                ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                for (final c in MaterialCategory.values)
                  _list(
                    sortMaterials([
                      for (final s in widget.stacks)
                        if (s.category == c &&
                            (query.isEmpty ||
                                materialTitle(s).toLowerCase().contains(query)))
                          s,
                    ], _sort),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(final List<MaterialStack> stacks) {
    if (stacks.isEmpty) {
      return Center(child: Text(tr('No materials.')));
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [for (final s in stacks) _MaterialRow(s)],
    );
  }
}

class _MaterialRow extends StatelessWidget {
  const _MaterialRow(this.stack);

  final MaterialStack stack;

  @override
  Widget build(final BuildContext context) {
    final cap = stack.cap;
    final full = cap != null && stack.count >= cap;
    return Padding(
      key: ValueKey('material-${stack.name}'),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (stack.grade != null)
                Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: EdnaTheme.orange),
                  ),
                  child: Text('G${stack.grade}'),
                ),
              Expanded(child: Text(materialTitle(stack))),
              Text(
                cap == null ? '${stack.count}' : '${stack.count} / $cap',
                style: TextStyle(
                  color: full ? EdnaTheme.danger : EdnaTheme.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (cap != null)
            LinearProgressIndicator(
              key: ValueKey('material-bar-${stack.name}'),
              value: (stack.count / cap).clamp(0.0, 1.0),
              color: full ? EdnaTheme.danger : EdnaTheme.orange,
            ),
        ],
      ),
    );
  }
}
