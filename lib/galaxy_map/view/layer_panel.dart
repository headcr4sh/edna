import 'dart:async';

import 'package:edna/emergency/open_link.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/view/map_layers.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/widgets/hud_row.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:material_ui/material_ui.dart';

/// Legend and destination browser. Opening a category also shows it on the map.
class GalaxyLayerPanel extends StatefulWidget {
  const GalaxyLayerPanel({
    super.key,
    required this.anchor,
    required this.layers,
    required this.current,
    required this.selection,
    this.carrierCountdown,
    required this.historyOptions,
    required this.onToggle,
    required this.onSelect,
    required this.onFit,
    required this.onClose,
    required this.onRetry,
    this.showSelection = false,
  });

  final Alignment anchor;
  final MapLayers layers;
  final GalaxySystem? current;
  final MapMarker? selection;
  final String? carrierCountdown;
  final Widget historyOptions;
  final ValueChanged<MapLayer> onToggle;
  final void Function(GalaxySystem, MapLayer) onSelect;
  final ValueChanged<List<GalaxySystem>> onFit;
  final VoidCallback onClose;
  final VoidCallback onRetry;
  final bool showSelection;

  @override
  State<GalaxyLayerPanel> createState() => _GalaxyLayerPanelState();
}

class _GalaxyLayerPanelState extends State<GalaxyLayerPanel> {
  MapLayer? _category;
  late bool _selection = widget.showSelection;
  final _search = TextEditingController();
  String _filter = '';
  (List<MapPlace>, GalaxySystem?, String)? _previous;
  List<({MapPlace place, double? distance})> _matches = const [];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _browse(MapLayer? layer) {
    if (layer != null &&
        layer.hasPlaces &&
        !widget.layers.enabled.contains(layer)) {
      widget.onToggle(layer);
    }
    setState(() {
      _category = layer;
      _selection = false;
      _search.clear();
      _filter = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final category = _category;
    final selected = _selection ? widget.selection : null;
    final home = category == null && selected == null;
    final list = widget.layers.listings[category];
    final search = list != null && list.length > 8;
    final theme = Theme.of(context);
    final panel = Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.96),
      shape: const HudBorder(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (home)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(Icons.layers, size: 20),
                )
              else
                IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: tr('Back to map layers'),
                  onPressed: () => _browse(null),
                ),
              Expanded(
                child: Text(
                  selected?.star.name ?? category?.label ?? tr('Map layers'),
                  style: theme.textTheme.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (list != null && list.any((p) => p.star != null))
                IconButton(
                  icon: const Icon(Icons.center_focus_strong),
                  tooltip: tr('Fit layer to view'),
                  onPressed: () =>
                      widget.onFit([for (final p in list) ?p.star]),
                ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: tr('Close'),
                onPressed: widget.onClose,
              ),
            ],
          ),
          SizedBox(
            height: 1,
            child: !widget.layers.failed && widget.layers.needsLoad
                ? const LinearProgressIndicator()
                : null,
          ),
          if (widget.layers.failed)
            TextButton.icon(
              icon: const Icon(Icons.refresh),
              label: Text(tr('Retry loading map layers')),
              onPressed: widget.onRetry,
            ),
          Flexible(
            child: switch (category) {
              MapLayer.history => SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: widget.historyOptions,
              ),
              _ =>
                home ? _legend() : _places(category, selected, search: search),
            },
          ),
        ],
      ),
    );
    // Let short menus grow both ways from the toolbar, but keep a search
    // field stationary when filtering reduces the number of matches.
    return Align(
      alignment: search ? Alignment.topCenter : widget.anchor,
      child: panel,
    );
  }

  Widget _legend() => ListView(
    primary: false,
    shrinkWrap: true,
    padding: const EdgeInsets.symmetric(vertical: 4),
    children: [
      for (final layer in MapLayer.values)
        if (layer != MapLayer.colonies || widget.layers.coloniesAllowed) ...[
          if (layer == MapLayer.carrier)
            _section('${tr('My fleet')} · ${tr('Last known position')}'),
          if (layer == MapLayer.ruins) _section(tr('Xenology')),
          if (layer == MapLayer.giants)
            _section('Galactic Exploration Catalog'),
          if (layer == MapLayer.colonies) _section(tr('Colonisation')),
          _row(layer),
        ],
    ],
  );

  Widget _illustrationNote() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
    child: Text(
      tr(
        'Illustrations at GEC and GMP reference systems. Shapes, colours and sizes are estimated from descriptions and nebula types.',
      ),
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  Widget _colonyNote() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
    child: Text(
      [
        tr(
          'The {count} colonies nearest to you and to where the map rests, as Spansh knows them. Systems that were populated before colonisation are not included.',
          {'count': MapLayers.colonyCount},
        ),
        if (widget.layers.coloniesError case final error?)
          tr('Spansh could not be reached: {error}', {'error': '$error'}),
      ].join('\n\n'),
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  Widget _screenshotNote() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
    child: Text(
      tr('Screenshots which do not say where they were taken: {count}', {
        'count': widget.layers.unplacedScreenshots,
      }),
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 3),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        letterSpacing: 0.8,
      ),
    ),
  );

  Widget _row(MapLayer layer) {
    final active = widget.layers.enabled.contains(layer);
    return Row(
      children: [
        Expanded(
          child: HudRow(
            onTap: () => widget.onToggle(layer),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
              child: Row(
                children: [
                  layer.icon(size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Builder(
                      builder: (context) => Text(
                        layer.label,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: HudRow.isLit(context) ? HudRow.onLit : null,
                        ),
                      ),
                    ),
                  ),
                  HudToggle(
                    value: active,
                    shrinkWrap: true,
                    onChanged: (_) => widget.onToggle(layer),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: layer.hasPlaces || layer == MapLayer.history
              ? IconButton(
                  tooltip: layer == MapLayer.history
                      ? tr('Flight history options')
                      : tr('Browse {category}', {'category': layer.label}),
                  icon: const Icon(Icons.chevron_right, size: 20),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _browse(layer),
                )
              : null,
        ),
      ],
    );
  }

  Widget _places(
    MapLayer? category,
    MapMarker? selected, {
    required bool search,
  }) {
    final source =
        selected?.places ??
        widget.layers.listings[category] ??
        const <MapPlace>[];
    final current = widget.current;
    // Pointer movement rebuilds the surrounding map, but the order changes
    // only when the locations, commander position or filter change.
    final inputs = (source, current, _filter);
    if (_previous != inputs) {
      _previous = inputs;
      _matches =
          [
            for (final place in source)
              if (_filter.isEmpty ||
                  '${place.system} ${place.title}'.toLowerCase().contains(
                    _filter,
                  ))
                (
                  place: place,
                  distance: current == null
                      ? null
                      : place.star?.distanceTo(current),
                ),
          ]..sort((a, b) {
            final order = (a.distance ?? double.infinity).compareTo(
              b.distance ?? double.infinity,
            );
            return order != 0
                ? order
                : a.place.system.compareTo(b.place.system);
          });
    }
    final matches = _matches;
    final note =
        category == MapLayer.volumes ||
        category == MapLayer.colonies ||
        category == MapLayer.screenshots &&
            widget.layers.unplacedScreenshots > 0;
    final headerCount = (note ? 1 : 0) + (search ? 1 : 0);
    final empty = matches.isEmpty && !widget.layers.needsLoad;
    return ListView.builder(
      primary: false,
      shrinkWrap: true,
      key: ValueKey(category),
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: matches.length + headerCount + (empty ? 1 : 0),
      itemBuilder: (context, index) {
        if (note && index == 0) {
          return switch (category) {
            MapLayer.colonies => _colonyNote(),
            MapLayer.screenshots => _screenshotNote(),
            _ => _illustrationNote(),
          };
        }
        if (index < headerCount) {
          return Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                hintText: tr('Search'),
                suffixText: '${matches.length}',
              ),
              onChanged: (text) =>
                  setState(() => _filter = text.toLowerCase().trim()),
            ),
          );
        }
        if (empty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _filter.isEmpty ? tr('No known locations') : tr('No matches'),
            ),
          );
        }
        final item = matches[index - headerCount];
        final p = item.place;
        final nameFirst =
            p.gecId != null ||
            p.layer.fleet ||
            p.layer == MapLayer.volumes ||
            p.layer == MapLayer.nebulae;
        final title = nameFirst ? p.title : p.system;
        final subtitle = [
          if (nameFirst) p.system else '${p.layer.label}  ${p.title}',
          if (p.star == null)
            tr('Position unknown')
          else if (item.distance != null)
            formatLightYears(item.distance!),
        ].join(' · ');
        return InkWell(
          onTap: p.star == null
              ? null
              : () => widget.onSelect(p.star!, p.layer),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                p.layer.icon(size: 18, destination: p.departure != null),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (p.departure != null &&
                          widget.carrierCountdown != null)
                        Text(
                          widget.carrierCountdown!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (p.gecId != null)
                  IconButton(
                    icon: const Icon(Icons.open_in_new, size: 16),
                    tooltip: tr('Open in Galactic Exploration Catalog'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(
                      openLink(
                        Uri.https('edastro.com', '/gec/view/${p.gecId}'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
