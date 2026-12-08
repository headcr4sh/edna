import 'package:edna/l10n/tr.dart';
import 'package:edna/materials/locker_tracker.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// What the ship locker and the backpack hold, item by item.
class LockerPage extends StatelessWidget {
  const LockerPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => session.isLoading
            ? const EliteSpinner(size: 80)
            : LockerView(state: session.locker),
      ),
    );
  }
}

String lockerCategoryTitle(final LockerCategory c) => switch (c) {
  LockerCategory.items => tr('Items'),
  LockerCategory.components => tr('Components'),
  LockerCategory.consumables => tr('Consumables'),
  LockerCategory.data => tr('Data'),
};

/// The ship locker and the backpack in two tabs, grouped by kind of item.
class LockerView extends StatefulWidget {
  const LockerView({super.key, required this.state});

  final LockerState state;

  @override
  State<LockerView> createState() => _LockerViewState();
}

class _LockerViewState extends State<LockerView> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    List<LockerStack> filter(final List<LockerStack> all) => [
      for (final s in all)
        if (query.isEmpty || s.title.toLowerCase().contains(query)) s,
    ];
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              key: const ValueKey('locker-search'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: tr('Search items'),
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          TabBar(
            tabs: [
              Tab(
                key: const ValueKey('locker-tab-locker'),
                text: tr('Ship locker'),
              ),
              Tab(
                key: const ValueKey('locker-tab-backpack'),
                text: tr('Backpack'),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _list(filter(widget.state.shipLocker)),
                _list(filter(widget.state.backpack)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(final List<LockerStack> stacks) {
    if (stacks.isEmpty) return Center(child: Text(tr('Nothing here.')));
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final cat in LockerCategory.values)
          if (stacks.any((s) => s.category == cat)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                lockerCategoryTitle(cat).toUpperCase(),
                style: TextStyle(
                  color: EdnaTheme.orange,
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            for (final s in stacks.where((s) => s.category == cat))
              Padding(
                key: ValueKey('locker-${cat.name}-${s.name}'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(s.title)),
                    Text(
                      '${s.count}',
                      style: TextStyle(
                        color: EdnaTheme.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
          ],
      ],
    );
  }
}
