import 'dart:math' as math;

import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_body.dart';

/// The range of estimated credits for an observation.
typedef PayoutRange = ({int low, int high});

/// One upper estimate per signal, before applying the exploration filters.
typedef BioPayout = ({int low, int high, List<int> signalMaxima});

/// The identified value of a bio signal, or the range for its possible species.
PayoutRange? bioSignalPayout(
  final SurveyGenus signal,
  final Iterable<BioSpecies> candidates,
) {
  if (signal.species case final species?) {
    return (low: species.value, high: species.value);
  }
  if (signal.symbol != null) return null;
  final genus = bioSymbol(signal.id);
  final matches = candidates.where((final species) => species.genus == genus);
  final species = matches.isEmpty ? speciesOfGenus(signal.id) : matches;
  if (species.isEmpty) return null;
  final values = species.map((final species) => species.value);
  return (low: values.reduce(math.min), high: values.reduce(math.max));
}

/// Estimated cartographics and exobiology value of a single surveyed system.
final class SurveyPayout {
  const SurveyPayout._({
    required this.scanned,
    required this.potential,
    required this.partial,
    required this.bioByBody,
  });

  /// Credits represented by scans, mappings and completed genetic analyses.
  final int scanned;

  /// The combined value attainable with the bodies and signals we can price.
  final PayoutRange potential;

  /// Whether bodies or signals remain outside the estimate.
  final bool partial;

  /// The estimated biological payout range by body ID, where available.
  final Map<int, BioPayout> bioByBody;

  /// Estimates [survey], including the confirmed bodies in its matching [map].
  factory SurveyPayout.estimate(
    final SystemSurvey survey, [
    final SystemMap? map,
  ]) {
    var scanned = 0;
    var low = 0;
    var high = 0;
    var partial = false;
    final bioByBody = <int, BioPayout>{};

    void addCartographics(final SurveyBody? progress, final SystemBody? body) {
      final scan =
          progress?.scanValue ??
          (body == null
              ? null
              : estimateScanValue(
                  body,
                  firstDiscovered: body.wasDiscovered == false,
                ));
      final mapping =
          progress?.mapValue ??
          (body == null
              ? null
              : estimateMappingValue(
                  body,
                  efficient: progress?.mappingEfficient ?? true,
                  firstMapped: (progress?.wasMapped ?? body.wasMapped) == false,
                ));
      final star = body?.kind == BodyKind.star || progress?.star == true;
      if (scan == null || (!star && mapping == null)) partial = true;
      final total = (scan ?? 0) + (mapping ?? 0);
      low += total;
      high += total;
      if (progress?.scanned == true) scanned += scan ?? 0;
      if (progress?.mapped == true) scanned += mapping ?? 0;
    }

    final byId = {for (final body in survey.bodies) body.id: body};
    final byName = {for (final body in survey.bodies) body.name: body};
    final matched = <SurveyBody>{};
    var knownBodies = 0;
    for (final body in map?.bodies ?? const <SystemBody>[]) {
      if (!body.countsForDiscovery) continue;
      final progress = byId[body.id] ?? byName[body.name];
      if (progress != null && !matched.add(progress)) continue;
      addCartographics(progress, body);
      if (body.landable == true && progress?.scanned != true) partial = true;
      knownBodies++;
    }
    for (final body in survey.bodies) {
      if (!matched.contains(body)) {
        addCartographics(body, null);
        if (body.scanned) knownBodies++;
      }
      if (body.bio == 0 && body.genuses.isEmpty) continue;
      final candidates = body.possibleSpecies;
      final knownGenera = <String>{};
      var bioLow = 0;
      final signalMaxima = <int>[];
      for (final signal in body.genuses) {
        knownGenera.add(signal.species?.genus ?? bioSymbol(signal.id));
        final payout = bioSignalPayout(signal, candidates);
        if (payout == null) {
          partial = true;
          continue;
        }
        bioLow += payout.low;
        signalMaxima.add(payout.high);
        if (signal.done && signal.species != null) scanned += payout.low;
      }
      final unassigned = body.bio - body.genuses.length;
      if (unassigned > 0) {
        // Distinct candidate genera fill unassigned signals. Species of the
        // same genus are alternative values for a single signal.
        final byGenus = <String, PayoutRange>{};
        for (final candidate in candidates) {
          if (knownGenera.contains(candidate.genus)) continue;
          byGenus.update(
            candidate.genus,
            (payout) => (
              low: math.min(payout.low, candidate.value),
              high: math.max(payout.high, candidate.value),
            ),
            ifAbsent: () => (low: candidate.value, high: candidate.value),
          );
        }
        final minima = byGenus.values.map((payout) => payout.low).toList()
          ..sort();
        final maxima = byGenus.values.map((payout) => payout.high).toList()
          ..sort((a, b) => b.compareTo(a));
        bioLow += minima.take(unassigned).fold(0, (a, b) => a + b);
        signalMaxima.addAll(maxima.take(unassigned));
        if (byGenus.length < unassigned) partial = true;
      }
      final bioHigh = signalMaxima.fold(0, (a, b) => a + b);
      low += bioLow;
      high += bioHigh;
      if (bioHigh > 0) {
        bioByBody[body.id] = (
          low: bioLow,
          high: bioHigh,
          signalMaxima: List.unmodifiable(signalMaxima),
        );
      }
    }
    final totalBodies = survey.bodyCount ?? map?.bodyCount;
    final bodiesMissing = totalBodies == null
        ? !survey.allFound && map?.allBodiesFound != true
        : knownBodies < totalBodies;
    return SurveyPayout._(
      scanned: scanned,
      potential: (low: low, high: high),
      partial: partial || bodiesMissing,
      bioByBody: Map.unmodifiable(bioByBody),
    );
  }
}
