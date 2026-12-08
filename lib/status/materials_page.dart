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
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => session.isLoading
            ? const EliteSpinner(size: 80)
            : MaterialsView(stacks: session.shipMaterials),
      ),
    );
  }
}

/// The name of [stack] in the language of the app.
String materialTitle(final MaterialStack stack) {
  final info = stack.info;
  if (info != null && TrLocale.language == 'de') return info.german;
  return stack.title;
}

/// [stacks] in three tabs with a search field.
class MaterialsView extends StatefulWidget {
  const MaterialsView({super.key, required this.stacks});

  final List<MaterialStack> stacks;

  @override
  State<MaterialsView> createState() => _MaterialsViewState();
}

class _MaterialsViewState extends State<MaterialsView> {
  final _search = TextEditingController();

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
                  _list([
                    for (final s in widget.stacks)
                      if (s.category == c &&
                          (query.isEmpty ||
                              materialTitle(s).toLowerCase().contains(query)))
                        s,
                  ]),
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
