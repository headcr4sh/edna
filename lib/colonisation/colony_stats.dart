import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/system_map/system_station.dart';

/// Frontier's revised system development weights in percent.
/// https://www.reddit.com/r/EliteDangerous/comments/1ovc3eq/
enum ColonyStat {
  score('System score'),
  growth('Population growth'),
  capacity('Population capacity'),
  security('Security', 140, 90),
  wealth('Wealth', 140, 75),
  tech('Tech level', 120, 75),
  living('Standard of living', 140, 80),
  development('Development level', 140, 90);

  const ColonyStat(this.label, [this.primary = 100, this.other = 100]);
  final String label;
  final int primary, other;
}

typedef Contribution = ({
  SystemStation station,
  String type,
  String subtype,
  int normalAmount,
  int amount,
});

/// Store hundredths of points to keep the sum exact, including penalties.
class ColonyStats {
  ColonyStats(Iterable<SystemStation> stations) {
    for (final station in stations) {
      final type = facilityType(station.resolvedType);
      final subtype = facilityLayouts[type]?.containsKey('') == true
          ? ''
          : station.subtype;
      final points = facilityPoints[(type, subtype)];
      final primary = station.port && station.primaryPort;
      if (points == null) {
        missing.add(station);
        continue;
      }
      for (final stat in ColonyStat.values) {
        final base = points[stat.index];
        if (base == 0) continue;
        final percent = primary ? stat.primary : stat.other;
        rows[stat]!.add((
          station: station,
          type: type!,
          subtype: subtype!,
          normalAmount: base * stat.other,
          amount: base * percent,
        ));
      }
    }
    for (final list in rows.values) {
      list.sort((a, b) => b.amount.compareTo(a.amount));
    }
  }

  final missing = <SystemStation>[];
  final rows = {for (final stat in ColonyStat.values) stat: <Contribution>[]};
  double total(ColonyStat stat) =>
      rows[stat]!.fold<int>(0, (n, r) => n + r.amount) / 100;
}

// Raven Colonial, njthomson and contributors. Columns follow ColonyStat.
// https://github.com/njthomson/RavenColonialWeb/blob/main/src/site-data.ts
// dart format off
const facilityPoints = <(String,String),List<int>>{
  ('Coriolis', ''): [8, 1, 1, -2, 3, 2, 3, 3],
  ('AsteroidBase', ''): [8, 1, 1, -1, 5, 3, -4, 7],
  ('Dodec', ''): [15, 8, 4, -4, 9, 8, 7, 10],
  ('Ocellus', ''): [15, 5, 1, -3, 8, 7, 5, 9],
  ('Orbis', ''): [15, 5, 1, -3, 8, 7, 5, 9],
  ('Outpost', 'Commercial'): [3, 1, 1, -1, 3, 0, 5, 0],
  ('Outpost', 'Industrial'): [3, 1, 1, 0, 0, 3, 0, 3],
  ('Outpost', 'Pirate'): [3, 1, 1, -2, 3, 0, 0, 0],
  ('Outpost', 'Civilian'): [3, 1, 1, -1, 1, 0, 2, 1],
  ('Outpost', 'Scientific'): [3, 1, 1, 0, 0, 3, 0, 0],
  ('Outpost', 'Military'): [3, 1, 1, 2, 0, 0, 0, 0],
  ('Installation', 'Satellite'): [3, 0, 0, 0, 1, 0, 2, 1],
  ('Installation', 'Communication'): [3, 0, 0, 1, 0, 3, 0, 0],
  ('Installation', 'Space Farm'): [2, 0, 0, 0, 0, 0, 5, 1],
  ('Installation', 'Pirate Base'): [3, 0, 0, -4, 4, 0, 0, 0],
  ('Installation', 'Mining/Industrial'): [2, 0, 0, 0, 4, 0, -2, 0],
  ('Installation', 'Relay'): [3, 0, 0, 1, 0, 0, 0, 1],
  ('Installation', 'Military'): [4, 0, 0, 7, 0, 0, 0, 0],
  ('Installation', 'Security'): [3, 0, 0, 9, 0, 0, 3, 3],
  ('Installation', 'Government'): [3, 0, 0, 2, 0, 0, 7, 3],
  ('Installation', 'Medical'): [4, 0, 0, 0, 0, 3, 5, 0],
  ('Installation', 'Research'): [4, 0, 0, 0, 0, 8, 0, 3],
  ('Installation', 'Tourist'): [3, 0, 0, -3, 6, 0, 0, 3],
  ('Installation', 'Space Bar'): [4, 0, 0, -2, 3, 0, 3, 0],
  ('CraterOutpost', 'Civilian'): [4, 2, 1, -2, 0, 0, 3, 0],
  ('CraterOutpost', 'Industrial'): [4, 1, 1, -1, 3, 0, 0, 0],
  ('CraterOutpost', 'Scientific'): [4, 1, 1, -1, 0, 5, 0, 1],
  ('CraterPort', ''): [15, 10, 10, -3, 5, 5, 7, 10],
  ('OnFootSettlement', 'Agriculture • Small'): [1, 1, 1, 0, 0, 0, 3, 0],
  ('OnFootSettlement', 'Agriculture • Medium'): [2, 1, 1, 0, 0, 0, 7, 0],
  ('OnFootSettlement', 'Agriculture • Large'): [4, 1, 1, 0, 0, 0, 10, 0],
  ('OnFootSettlement', 'Mining • Small'): [1, 1, 1, 0, 3, 0, 0, 0],
  ('OnFootSettlement', 'Mining • Medium'): [2, 1, 1, 0, 5, 0, 0, 0],
  ('OnFootSettlement', 'Mining • Large'): [4, 1, 1, 0, 8, 2, -2, 0],
  ('OnFootSettlement', 'Industrial • Small'): [1, 1, 1, 0, 0, 0, 0, 3],
  ('OnFootSettlement', 'Industrial • Medium'): [2, 1, 1, 0, 0, 0, 0, 6],
  ('OnFootSettlement', 'Industrial • Large'): [4, 1, 1, 0, 3, 0, 0, 9],
  ('OnFootSettlement', 'Military • Small'): [1, 1, 1, 2, 0, 0, 0, 0],
  ('OnFootSettlement', 'Military • Medium'): [2, 1, 1, 4, 0, 0, 0, 0],
  ('OnFootSettlement', 'Military • Large'): [4, 1, 1, 7, 0, 0, 0, 3],
  ('OnFootSettlement', 'Bio • Small'): [2, 1, 1, 0, 0, 3, 0, 1],
  ('OnFootSettlement', 'Bio • Medium'): [2, 1, 1, 0, 0, 7, 0, 1],
  ('OnFootSettlement', 'Bio • Large'): [4, 1, 1, 0, 0, 10, 0, 3],
  ('OnFootSettlement', 'Tourist • Small'): [1, 1, 1, -1, 1, 0, 0, 0],
  ('OnFootSettlement', 'Tourist • Medium'): [2, 1, 1, -1, 3, 0, 0, 0],
  ('OnFootSettlement', 'Tourist • Large'): [4, 1, 1, -2, 5, 0, 0, 0],
  ('Hub', 'Extraction'): [5, 1, 1, 0, 10, 0, -4, 3],
  ('Hub', 'Civilian'): [5, 1, 1, -3, 0, 0, 3, 3],
  ('Hub', 'Exploration'): [5, 1, 1, -1, 0, 7, 0, 3],
  ('Hub', 'Outpost'): [5, 1, 1, -2, 0, 0, 3, 3],
  ('Hub', 'Scientific'): [5, 1, 1, 0, 0, 10, 0, 0],
  ('Hub', 'Military'): [5, 1, 1, 10, 0, 0, 0, 0],
  ('Hub', 'Refinery'): [5, 1, 1, -1, 5, 3, -2, 7],
  ('Hub', 'High Tech'): [5, 1, 1, -2, 3, 10, 0, 0],
  ('Hub', 'Industrial'): [5, 1, 1, 0, 5, 3, -4, 3],
};
