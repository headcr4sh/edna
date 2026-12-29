import 'package:edna/colonisation/site_details.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/surface_position.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:material_ui/material_ui.dart';

class SurfaceDetails extends StatefulWidget {
  const SurfaceDetails({
    super.key,
    required this.spot,
    required this.map,
    required this.clock,
  });
  final SurfaceSpot spot;
  final SystemMap map;
  final ValueListenable<DateTime> clock;

  @override
  State<SurfaceDetails> createState() => _SurfaceDetailsState();
}

class _SurfaceDetailsState extends State<SurfaceDetails> {
  late List<SurfaceSun> _suns = _sources();
  List<SurfaceSun> _sources() =>
      SurfaceSun.forSpot(widget.map, widget.spot).toList();
  final _events = <SurfaceSun, SunEvents>{};
  DateTime? _last;

  @override
  void didUpdateWidget(SurfaceDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spot != oldWidget.spot ||
        !listEquals(widget.map.bodies, oldWidget.map.bodies)) {
      _suns = _sources();
      _events.clear();
    }
  }

  Widget _sun(SurfaceSun sun, DateTime time) {
    final sky = sun.at(time);
    if (sky == null) return const SizedBox.shrink();
    final cached = _events[sun];
    bool reached(DateTime? t) => t != null && !time.isBefore(t);
    if (cached == null ||
        reached(cached.until) ||
        reached(cached.rise) ||
        reached(cached.set)) {
      _events[sun] = sun.events(time);
    }
    final events = _events[sun]!;
    String angle(double a) => '${formatDecimal(a, digits: 1)}°';
    String event(DateTime? t) {
      if (t != null) return formatDateTime(t, seconds: true);
      final until = events.until;
      return until == null
          ? tr('Never')
          : tr('None until {time}', {'time': formatDateTime(until)});
    }

    return DetailFacts(
      title: _suns.length > 1 ? sun.star.body.name : null,
      facts: [
        (tr('Elevation'), angle(sky.elevation)),
        (tr('Azimuth'), sky.azimuth == null ? '—' : angle(sky.azimuth!)),
        (tr('Sunrise'), event(events.rise)),
        (tr('Sunset'), event(events.set)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DateTime>(
    valueListenable: widget.clock,
    builder: (context, time, _) {
      if (_last?.isAfter(time) == true) _events.clear();
      _last = time;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailFacts(
            title: tr('Surface Position'),
            facts: facilityLocationFacts(
              null,
              widget.spot.latitude,
              widget.spot.longitude,
              null,
            ),
          ),
          for (final sun in _suns) _sun(sun, time),
          if (_suns.isEmpty)
            Text(
              tr('Insufficient rotation or orbit data'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      );
    },
  );
}
