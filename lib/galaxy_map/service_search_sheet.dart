import 'package:edna/codex/codex.dart' show landingPadOf;
import 'package:edna/codex/codex_detail_page.dart' show padSize;
import 'package:edna/galaxy_map/service_search.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/elite_loader.dart';
import 'package:material_ui/material_ui.dart';

/// The name of [kind] for the player.
String serviceKindTitle(final ServiceKind kind) => switch (kind) {
  ServiceKind.nearest => tr('Station'),
  ServiceKind.recordCleaner => tr('Record Cleaner'),
  ServiceKind.materialTraderRaw => tr('Material trader (raw)'),
  ServiceKind.materialTraderManufactured => tr(
    'Material trader (manufactured)',
  ),
  ServiceKind.materialTraderEncoded => tr('Material trader (encoded)'),
  ServiceKind.technologyBrokerHuman => tr('Technology broker (human)'),
  ServiceKind.technologyBrokerGuardian => tr('Technology broker (guardian)'),
  ServiceKind.largePad => tr('Large landing pad'),
  ServiceKind.scoopable => tr('Scoopable star'),
  ServiceKind.colony => tr('Colony'),
};

/// Opens the "Find nearest..." sheet, measuring from [reference], for the
/// current ship.
Future<void> showServiceSearch(
  final BuildContext context, {
  required final String? reference,
  final ServiceKind initial = ServiceKind.nearest,
  final bool colonies = false,
  final ServiceSearch? search,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (final context) => ServiceSearchSheet(
    reference: reference,
    initial: initial,
    colonies: colonies,
    search: search,
    shipPad: landingPadOf(SessionStorage().ship?.ship),
  ),
);

/// Lists what Spansh knows near [reference]; tapping a result shows its
/// system on the galaxy map.
class ServiceSearchSheet extends StatefulWidget {
  const ServiceSearchSheet({
    super.key,
    required this.reference,
    this.initial = ServiceKind.nearest,
    this.colonies = false,
    this.search,
    this.shipPad,
  });

  final String? reference;
  final ServiceKind initial;

  /// Whether [ServiceKind.colony] is offered, see
  /// `SessionStorage.coloniesEnabled`.
  final bool colonies;
  final ServiceSearch? search;

  /// The landing pad the current ship needs, see `landingPadOf`: a station
  /// with only smaller pads is shown in red.
  final int? shipPad;

  @override
  State<ServiceSearchSheet> createState() => _ServiceSearchSheetState();
}

class _ServiceSearchSheetState extends State<ServiceSearchSheet> {
  late ServiceKind _kind = widget.initial;
  late final ServiceSearch _search = widget.search ?? ServiceSearch();
  Future<List<ServiceResult>>? _results;

  @override
  void initState() {
    super.initState();
    _run();
  }

  void _run() {
    final reference = widget.reference;
    _results = reference == null
        ? null
        : _search.find(ServiceQuery(_kind, reference));
  }

  @override
  Widget build(final BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: EdnaHeading(tr('Find nearest…')),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButton<ServiceKind>(
              key: const ValueKey('service-kind'),
              isExpanded: true,
              value: _kind,
              items: [
                for (final k in ServiceKind.values)
                  if (k != ServiceKind.colony || widget.colonies)
                    DropdownMenuItem(
                      value: k,
                      child: Text(serviceKindTitle(k)),
                    ),
              ],
              onChanged: (final k) => setState(() {
                _kind = k ?? _kind;
                _run();
              }),
            ),
          ),
          if (widget.reference != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                tr('From {system}', {'system': widget.reference!}),
                style: TextStyle(color: EdnaTheme.label),
              ),
            ),
          Expanded(child: _body()),
        ],
      ),
    ),
  );

  Widget _body() {
    final results = _results;
    if (results == null) {
      return Center(child: Text(tr('Your position is not known yet.')));
    }
    return FutureBuilder<List<ServiceResult>>(
      key: ValueKey(_kind),
      future: results,
      builder: (final context, final snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: EliteLoader());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              tr('Spansh could not be reached: {error}', {
                'error': snapshot.error,
              }),
              style: TextStyle(color: EdnaTheme.danger),
            ),
          );
        }
        final list = snapshot.data!;
        if (list.isEmpty) return Center(child: Text(tr('Nothing found.')));
        return ListView(
          children: [
            for (final r in list)
              ListTile(
                key: ValueKey('service-${r.system}-${r.name}'),
                title: Text(r.name),
                subtitle: _subtitle(r),
                trailing: Text(
                  '${r.distanceLy.toStringAsFixed(1)} ${tr('ly')}',
                ),
                onTap: () {
                  Navigator.maybeOf(context)?.pop();
                  showSystemOnGalaxyMap(r.system);
                },
              ),
          ],
        );
      },
    );
  }

  /// Where the result is and what it offers. Without a large pad, the
  /// largest pad stands out: in red if the current ship does not fit it.
  Widget _subtitle(final ServiceResult r) {
    final pad = r.largestPad;
    final parts = [
      if (r.name != r.system) TextSpan(text: r.system),
      if (r.star case final star?) TextSpan(text: star),
      if (r.faction case final faction?) TextSpan(text: faction),
      if (r.population != null)
        TextSpan(
          text: tr('{count} inhabitants', {
            'count': formatNumber(r.population!),
          }),
        ),
      if (r.arrivalLs != null)
        TextSpan(text: '${formatNumber(r.arrivalLs!.round())} ${tr('ls')}'),
      if (pad == 3)
        TextSpan(text: tr('large pad'))
      else if (pad != null)
        TextSpan(
          text: tr('largest pad: {size}', {'size': padSize(pad)}),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: (widget.shipPad ?? 0) > pad
                ? EdnaTheme.danger
                : EdnaTheme.orange,
          ),
        ),
      if (r.planetary == true) TextSpan(text: tr('planetary')),
    ];
    return Text.rich(
      key: ValueKey('service-detail-${r.system}-${r.name}'),
      TextSpan(
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0) const TextSpan(text: ' · '),
            part,
          ],
        ],
      ),
    );
  }
}
