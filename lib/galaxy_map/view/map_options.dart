import 'dart:math' as math;

/// Physical values at the centre of each Galaxy Map slider.
enum MapOption {
  starFar(50),
  starNear(0.5),
  fieldOfView(45),
  starScale(10),
  starSizeVariation(1),
  starDistanceFalloff(1.5),
  starOpacityFalloff(0),
  gridExtent(2),
  guideRadius(50),
  maxGuideLength(5),
  guideWidth(1.5),
  textScale(1);

  const MapOption(this.initial);
  final double initial;

  /// One decade either side of the centre. Scale the visible height for
  /// the lens so its angle always stays inside the perspective range.
  double valueAt(double position) {
    if (position == 0) return initial;
    if (this == starOpacityFalloff) {
      // Zero disables fading. The sign chooses which end of the view fades.
      return position.sign * (math.pow(11, position.abs()) - 1);
    }
    final factor = math.pow(10, position);
    if (this == fieldOfView) {
      return math.atan(math.tan(initial * math.pi / 360) * factor) *
          360 /
          math.pi;
    }
    return initial * factor;
  }

  double positionOf(double value) {
    if (value == initial) return 0;
    if (this == starOpacityFalloff) {
      return value.sign * math.log(1 + value.abs()) / math.log(11);
    }
    final ratio = this == fieldOfView
        ? math.tan(value * math.pi / 360) / math.tan(initial * math.pi / 360)
        : value / initial;
    return (math.log(ratio) / math.ln10).clamp(-1.0, 1.0);
  }
}

/// Immutable view settings. Only overrides are saved, in the units shown
/// in the panel, so absent settings continue to use the map defaults.
final class GalaxyMapOptions {
  const GalaxyMapOptions() : _values = const {};
  const GalaxyMapOptions._(this._values);

  final Map<MapOption, double> _values;

  bool get isDefault => _values.isEmpty;
  double operator [](MapOption option) => _values[option] ?? option.initial;

  double get starFar => this[MapOption.starFar];
  double get starNear => this[MapOption.starNear];
  double get fieldOfView => this[MapOption.fieldOfView];
  double get starScale => this[MapOption.starScale];
  double get starSizeVariation => this[MapOption.starSizeVariation];
  double get starDistanceFalloff => this[MapOption.starDistanceFalloff];
  double get starOpacityFalloff => this[MapOption.starOpacityFalloff];
  double get gridExtent => this[MapOption.gridExtent];
  double get guideRadius => this[MapOption.guideRadius];
  double get maxGuideLength => this[MapOption.maxGuideLength];
  double get guideWidth => this[MapOption.guideWidth];
  double get textScale => this[MapOption.textScale];

  GalaxyMapOptions withValue(MapOption option, double value) {
    if (!value.isFinite) return this;
    final next = value.clamp(option.valueAt(-1), option.valueAt(1));
    if (next == this[option]) return this;
    final values = {..._values};
    if (next == option.initial) {
      values.remove(option);
    } else {
      values[option] = next;
    }
    return GalaxyMapOptions._(values);
  }

  Map<String, double> toJson() => {
    for (final entry in _values.entries) entry.key.name: entry.value,
  };

  factory GalaxyMapOptions.fromJson(Object? source) {
    var result = const GalaxyMapOptions();
    if (source is Map) {
      for (final option in MapOption.values) {
        if (source[option.name] case final num value) {
          result = result.withValue(option, value.toDouble());
        }
      }
    }
    return result;
  }
}
