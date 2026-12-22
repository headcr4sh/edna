// Trains assets/activities-model.json from tool/activity_examples.json, see
// doc/activity-suitability.md:
//
//   dart run tool/train_activity_model.dart
//
// No random numbers and nothing from outside: the same examples always give
// the same model.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:edna/ship/activity_model.dart';

/// A loadout by what the model looks at, and how suitable it should be.
typedef Example = ({Map<String, double> measures, double suitability});

/// The factors and examples of [style] as the file of examples has them.
(List<ActivityFactor>, List<Example>) readStyle(
  final Map<String, dynamic> style,
) {
  Map<String, double> numbers(final Object? json) => {
    for (final e in (json as Map<String, dynamic>).entries)
      e.key: (e.value as num).toDouble(),
  };
  final complete = numbers(style['complete']);
  return (
    [
      for (final e in (style['factors'] as Map<String, dynamic>).entries)
        ActivityFactor.fromJson({
          'measure': e.key,
          ...e.value as Map<String, dynamic>,
        }),
    ],
    [
      for (final e in style['examples'] as List)
        (
          measures: {...complete, ...numbers((e as Map)['with'])},
          suitability: (e['suitability'] as num).toDouble(),
        ),
    ],
  );
}

/// The penalties with the least squared error over [examples], by gradient
/// descent (Adam). Each is the logistic function of a weight, thus in 0..1.
List<ActivityFactor> fit(
  final List<ActivityFactor> factors,
  final List<Example> examples,
) {
  final count = factors.length;
  final gaps = [
    for (final e in examples)
      [for (final f in factors) 1 - f.score(e.measures[f.measure]!)],
  ];
  final weights = List.filled(count, 0.0);
  final mean = List.filled(count, 0.0), square = List.filled(count, 0.0);
  const steps = 4000, rate = 0.02, b1 = 0.9, b2 = 0.999;
  double penalty(final int i) => 1 / (1 + math.exp(-weights[i]));
  for (var step = 1; step <= steps; step++) {
    final penalties = [for (var i = 0; i < count; i++) penalty(i)];
    final slope = List.filled(count, 0.0);
    for (final (n, example) in examples.indexed) {
      final kept = [
        for (var i = 0; i < count; i++) 1 - penalties[i] * gaps[n][i],
      ];
      final score = kept.fold(1.0, (a, b) => a * b);
      final error = score - example.suitability;
      for (var i = 0; i < count; i++) {
        final p = penalties[i];
        slope[i] -= 2 * error * score / kept[i] * gaps[n][i] * p * (1 - p);
      }
    }
    for (var i = 0; i < count; i++) {
      mean[i] = b1 * mean[i] + (1 - b1) * slope[i];
      square[i] = b2 * square[i] + (1 - b2) * slope[i] * slope[i];
      final m = mean[i] / (1 - math.pow(b1, step));
      final v = square[i] / (1 - math.pow(b2, step));
      weights[i] -= rate * m / (math.sqrt(v) + 1e-8);
    }
  }
  return [
    for (final (i, f) in factors.indexed)
      ActivityFactor(
        f.measure,
        from: f.from,
        to: f.to,
        log: f.log,
        penalty: (penalty(i) * 1000).round() / 1000,
      ),
  ];
}

double score(final List<ActivityFactor> factors, final Example example) =>
    ActivityModel({
      '': {'': factors},
    }).rate('', example.measures).single.score;

/// The root of the mean squared error over [errors].
double rms(final Iterable<double> errors) => errors.isEmpty
    ? 0
    : math.sqrt(errors.fold(0.0, (a, e) => a + e * e) / errors.length);

/// The text of the asset for the file of [examples]; [report] gets a line on
/// how well each style was learned.
String trainActivityModel(
  final String examples, {
  final void Function(String line)? report,
}) {
  final json = jsonDecode(examples) as Map<String, dynamic>;
  final activities = json['activities'] as Map<String, dynamic>;
  final locations = json['locations'] as Map<String, dynamic>;
  List<Object> train(final String name, final Object? style) {
    final (factors, all) = readStyle(style as Map<String, dynamic>);
    final trained = fit(factors, all);
    if (report != null) {
      final seen = rms([
        for (final e in all) score(trained, e) - e.suitability,
      ]);
      // Each example in turn is judged by a model that never saw it.
      final unseen = rms([
        for (final (i, e) in all.indexed)
          if (all.length > 1)
            score(fit(factors, [...all.take(i), ...all.skip(i + 1)]), e) -
                e.suitability,
      ]);
      report(
        '$name: ${all.length} examples, '
        'error ${seen.toStringAsFixed(3)}, '
        'left out ${unseen.toStringAsFixed(3)}',
      );
    }
    return [for (final f in trained) f.toJson()];
  }

  return '${const JsonEncoder.withIndent('  ').convert({
    'format': ActivityModel.format,
    'activities': {
      for (final activity in activities.entries) activity.key: {for (final style in (activity.value as Map<String, dynamic>).entries) style.key: train('${activity.key}/${style.key}', style.value)},
    },
    'locations': {for (final activity in locations.entries) activity.key: train('${activity.key}/location', activity.value).single},
  })}\n';
}

void main() {
  final source = File('tool/activity_examples.json').readAsStringSync();
  final model = trainActivityModel(source, report: stdout.writeln);
  File('assets/activities-model.json').writeAsStringSync(model);
}
