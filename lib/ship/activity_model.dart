import 'dart:convert' show jsonDecode;
import 'dart:math' as math;

// Free of Flutter: tool/train_activity_model.dart trains with it.

/// One thing an activity needs. [score] is 0 at [from] and 1 at [to], which is
/// the lower one if less is better; [penalty] is what is lost at 0, learned
/// from examples.
final class ActivityFactor {
  const ActivityFactor(
    this.measure, {
    required this.from,
    required this.to,
    this.log = false,
    this.penalty = 0,
  });

  factory ActivityFactor.fromJson(final Map<String, dynamic> json) =>
      ActivityFactor(
        json['measure'] as String,
        from: (json['from'] as num).toDouble(),
        to: (json['to'] as num).toDouble(),
        log: json['log'] == true,
        penalty: (json['penalty'] as num?)?.toDouble() ?? 0,
      );

  final String measure;
  final double from, to;

  /// Whether each doubling counts the same, as for the size of a hold.
  final bool log;
  final double penalty;

  double score(final double value) {
    final less = to < from;
    if (less ? value >= from : value <= from) return 0;
    if (less ? value <= to : value >= to) return 1;
    return log
        ? math.log(value / from) / math.log(to / from)
        : (value - from) / (to - from);
  }

  /// What is left of 1 with [value].
  double kept(final double value) => 1 - penalty * (1 - score(value));

  Map<String, Object> toJson() => {
    'measure': measure,
    'from': from,
    'to': to,
    if (log) 'log': true,
    'penalty': penalty,
  };
}

/// Something a loadout lacks: [missing] entirely, or it could be more.
typedef ActivityGap = ({String measure, bool missing, double loss});

/// How well a loadout suits one way of following an activity.
typedef StyleFit = ({String style, double score, List<ActivityGap> gaps});

/// How well a loadout suits an activity, from 0 to 1: the product of
/// `1 - penalty * (1 - score)` over what the activity needs, so that nothing
/// makes up for a missing essential. See doc/activity-suitability.md.
final class ActivityModel {
  const ActivityModel(this.activities, {this.locations = const {}});

  static const format = 'edna-activities-v1';

  factory ActivityModel.fromJson(final String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    if (json['format'] != format) {
      throw const FormatException('Incompatible activity model');
    }
    return ActivityModel(
      {
        for (final activity
            in (json['activities'] as Map<String, dynamic>).entries)
          activity.key: {
            for (final style
                in (activity.value as Map<String, dynamic>).entries)
              style.key: [
                for (final factor in style.value as List)
                  ActivityFactor.fromJson(factor as Map<String, dynamic>),
              ],
          },
      },
      locations: {
        for (final e in (json['locations'] as Map<String, dynamic>).entries)
          e.key: ActivityFactor.fromJson(e.value as Map<String, dynamic>),
      },
    );
  }

  /// What each way of following each activity needs.
  final Map<String, Map<String, List<ActivityFactor>>> activities;

  /// How much the jumps to where an activity takes place matter. Without
  /// those that can be followed anywhere. Not part of [rate]: flying
  /// somewhere else makes no loadout better.
  final Map<String, ActivityFactor> locations;

  /// A gap costing less than this is not worth a hint.
  static const _worthTelling = 0.04;

  /// The styles of [activity], the best suited first. A factor whose measure
  /// is not known is left out.
  List<StyleFit> rate(
    final String activity,
    final Map<String, double> measures,
  ) {
    // Construction logistics use the same haulage requirements as trading.
    final key = activity == 'colonisation' ? 'trading' : activity;
    final fits = <StyleFit>[];
    for (final MapEntry(key: style, value: factors)
        in (activities[key] ?? const {}).entries) {
      var score = 1.0;
      final gaps = <ActivityGap>[];
      for (final factor in factors) {
        final value = measures[factor.measure];
        if (value == null) continue;
        final met = factor.score(value);
        final loss = factor.penalty * (1 - met);
        score *= 1 - loss;
        if (loss >= _worthTelling) {
          gaps.add((measure: factor.measure, missing: value <= 0, loss: loss));
        }
      }
      gaps.sort((a, b) => b.loss.compareTo(a.loss));
      // Between equals, the order of the model stays.
      var at = fits.length;
      while (at > 0 && fits[at - 1].score < score) {
        at--;
      }
      fits.insert(at, (style: style, score: score, gaps: gaps));
    }
    return fits;
  }
}
