import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/ship/module_names.dart';
import 'package:edna/station/station_services.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:flutter/material.dart';

/// What the docked station sells: modules and ships, searchable.
class StationPage extends StatelessWidget {
  const StationPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => StationView(services: session.station),
      ),
    );
  }
}

class StationView extends StatefulWidget {
  const StationView({super.key, required this.services});

  final StationServices services;

  @override
  State<StationView> createState() => _StationViewState();
}

class _StationViewState extends State<StationView> {
  String _query = '';

  @override
  Widget build(final BuildContext context) {
    final s = widget.services;
    if (s.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr(
              'Dock at a station and open the outfitting or the shipyard to '
              'see what it sells.',
            ),
            textAlign: TextAlign.center,
            key: const ValueKey('station-empty'),
          ),
        ),
      );
    }
    final q = _query.trim().toLowerCase();
    final modules =
        [for (final m in s.modules) (name: moduleName(m.item), price: m.price)]
            .where((m) => q.isEmpty || m.name.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final ships =
        [for (final x in s.ships) (name: shipTypeName(x.ship), price: x.price)]
            .where((m) => q.isEmpty || m.name.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    return ListView(
      key: const PageStorageKey('station'),
      padding: const EdgeInsets.all(12),
      children: [
        if (s.station != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              [?s.station, ?s.system].join(' · '),
              style: TextStyle(color: EdnaTheme.orange),
            ),
          ),
        TextField(
          key: const ValueKey('station-search'),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: tr('Search'),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 8),
        if (ships.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('station-ships'),
            title: tr('Shipyard'),
            children: [
              for (final x in ships)
                _line(x.name, x.price, ValueKey('station-ship-${x.name}')),
            ],
          ),
        if (modules.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('station-modules'),
            title: tr('Outfitting'),
            children: [
              for (final m in modules)
                _line(m.name, m.price, ValueKey('station-module-${m.name}')),
            ],
          ),
      ],
    );
  }

  Widget _line(final String name, final int price, final Key key) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(name)),
        Text(formatCredits(price)),
      ],
    ),
  );
}
