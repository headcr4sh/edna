import 'dart:async' show StreamSubscription, Timer;
import 'dart:io' show File, FileSystemEvent, FileSystemMoveEvent;

import 'package:edna/input/input_bindings_file.dart'
    show inputBindingsCustomFile;
import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;
import 'package:flutter/painting.dart' show Color;
import 'package:path/path.dart' as path;
import 'package:xml/xml.dart';

/// The colour matrix of `GraphicsConfigurationOverride.xml`, which players of
/// Elite Dangerous use to recolour the cockpit and the HUD.
///
/// The game computes the colour it draws from the colour it would draw by
/// default - the orange of the HUD - with three rows of three factors:
/// `red' = MatrixRed · (r, g, b)`, and likewise for green and blue. The
/// identity matrix is the default HUD.
final class HudColorMatrix {
  const HudColorMatrix(this.red, this.green, this.blue);

  /// The default HUD: nothing is changed.
  static const HudColorMatrix standard = HudColorMatrix([1, 0, 0], [0, 1, 0], [
    0,
    0,
    1,
  ]);

  final List<double> red;
  final List<double> green;
  final List<double> blue;

  /// The orange the game draws its HUD in without a matrix.
  static const Color defaultHud = Color(0xFFFF7100);

  /// [color] as the game would draw it with this matrix.
  Color apply(final Color color) {
    final input = [color.r, color.g, color.b];
    double row(final List<double> factors) {
      var sum = 0.0;
      for (var i = 0; i < 3; i++) {
        sum += factors[i] * input[i];
      }
      return sum.clamp(0.0, 1.0);
    }

    return Color.from(
      alpha: color.a,
      red: row(red),
      green: row(green),
      blue: row(blue),
    );
  }

  bool get isStandard => this == standard;

  Map<String, Object?> toJson() => {'red': red, 'green': green, 'blue': blue};

  static HudColorMatrix? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    List<double>? row(final Object? value) =>
        value is List && value.length == 3 && value.every((final v) => v is num)
        ? [for (final v in value) (v as num).toDouble()]
        : null;
    final r = row(json['red']);
    final g = row(json['green']);
    final b = row(json['blue']);
    return r == null || g == null || b == null ? null : HudColorMatrix(r, g, b);
  }

  /// Reads the matrix the game applies out of the text of a
  /// `GraphicsConfigurationOverride.xml`: `GUIColour/Default`. `null` if the
  /// file has none - which is how it looks for players who changed nothing - or
  /// is not understood.
  static HudColorMatrix? tryParse(final String xml) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xml);
    } on XmlException {
      return null;
    }
    final colour = document
        .findAllElements('GUIColour')
        .expand((final e) => e.findElements('Default'))
        .firstOrNull;
    if (colour == null) return null;
    List<double>? row(final String name) {
      final text = colour.getElement(name)?.innerText;
      if (text == null) return null;
      final values = text
          .split(RegExp(r'[\s,;]+'))
          .where((final s) => s.isNotEmpty)
          .map(double.tryParse)
          .toList();
      return values.length == 3 && !values.contains(null)
          ? values.cast<double>()
          : null;
    }

    final r = row('MatrixRed');
    final g = row('MatrixGreen');
    final b = row('MatrixBlue');
    return r == null || g == null || b == null ? null : HudColorMatrix(r, g, b);
  }

  @override
  bool operator ==(final Object other) =>
      other is HudColorMatrix &&
      _same(red, other.red) &&
      _same(green, other.green) &&
      _same(blue, other.blue);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(red),
    Object.hashAll(green),
    Object.hashAll(blue),
  );

  static bool _same(final List<double> a, final List<double> b) =>
      a[0] == b[0] && a[1] == b[1] && a[2] == b[2];

  @override
  String toString() => 'HudColorMatrix($red, $green, $blue)';
}

/// What the app is coloured like: the HUD of the game, or a colour the player
/// chose for E.D.N.A. on its server.
enum HudScheme {
  /// The colours of the game, see [HudColorMatrix]: its HUD orange, or what
  /// the player made of it in the configuration of the game.
  game(null),

  /// The orange of the HUD of Elite Dangerous, whatever the game is set to.
  orange(HudColorMatrix.defaultHud),

  /// The green of the phosphor of old computer screens.
  green(Color(0xFF41FF5A)),

  blue(Color(0xFF3FA9FF)),

  white(Color(0xFFE6EDF2)),

  cyan(Color(0xFF2EE6E6)),

  magenta(Color(0xFFFF4FD8)),

  purple(Color(0xFFA77BFF)),

  /// Light enough to read on the dark background.
  brown(Color(0xFFC8925A));

  const HudScheme(this.color);

  /// The accent of the scheme, `null` for [game], which takes the game's.
  final Color? color;

  /// The scheme called [name], `null` if there is none.
  static HudScheme? tryParse(final Object? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

/// The colours of the app: those of the HUD of Elite Dangerous, unless the
/// player chose another [scheme].
///
/// Where the game runs the matrix comes from its configuration file, see
/// [watch]; clients take over what their server says, see
/// `SessionStorage.applyServerState`. Everything which draws with
/// `EdnaTheme.orange` follows [matrix].
class HudColors extends ChangeNotifier {
  static final HudColors _instance = HudColors._internal();

  factory HudColors() => _instance;

  HudColors._internal();

  HudColorMatrix _matrix = HudColorMatrix.standard;

  HudColorMatrix get matrix => _matrix;

  HudScheme _scheme = HudScheme.game;

  /// The scheme in use; [matrix] only counts for [HudScheme.game].
  HudScheme get scheme => _scheme;

  set scheme(final HudScheme value) {
    if (value == _scheme) return;
    _scheme = value;
    notifyListeners();
  }

  /// The colour of the HUD: what the app draws its accents in.
  Color get accent => _scheme.color ?? _matrix.apply(HudColorMatrix.defaultHud);

  /// [color] - green for good, red for danger - as the app shows it: the
  /// game recolours those too, a scheme of E.D.N.A. leaves them be.
  Color status(final Color color) =>
      _scheme == HudScheme.game ? _matrix.apply(color) : color;

  /// How a picture drawn in the orange of the HUD is recoloured to match:
  /// with the game's matrix, as the game recolours its cockpit, or in the
  /// colour of the scheme, by brightness. A [ColorFilter.matrix]; `null`
  /// leaves the picture orange.
  List<double>? get pictureMatrix {
    final color = _scheme.color;
    if (color == null) {
      if (_matrix.isStandard) return null;
      return [
        for (final row in [_matrix.red, _matrix.green, _matrix.blue]) ...[
          ...row,
          0,
          0,
        ],
        ...[0, 0, 0, 1, 0],
      ];
    }
    if (color == HudColorMatrix.defaultHud) return null;
    // Weighed by brightness, so that the orange comes out as [color].
    const hud = HudColorMatrix.defaultHud;
    const weights = [0.299, 0.587, 0.114];
    final orange = weights[0] * hud.r + weights[1] * hud.g + weights[2] * hud.b;
    return [
      for (final channel in [color.r, color.g, color.b]) ...[
        for (final w in weights) channel * w / orange,
        0,
        0,
      ],
      ...[0, 0, 0, 1, 0],
    ];
  }

  /// What a server tells its clients: the scheme and the matrix of the
  /// game; `null` for the default HUD.
  Map<String, Object?>? toJson() {
    if (_scheme == HudScheme.game && _matrix.isStandard) return null;
    return {
      if (!_matrix.isStandard) ..._matrix.toJson(),
      if (_scheme != HudScheme.game) 'scheme': _scheme.name,
    };
  }

  /// Takes over what [toJson] made; `null` is the default HUD.
  void applyJson(final Object? json) {
    final matrix = HudColorMatrix.tryFromJson(json) ?? HudColorMatrix.standard;
    final scheme =
        HudScheme.tryParse(json is Map ? json['scheme'] : null) ??
        HudScheme.game;
    if (matrix == _matrix && scheme == _scheme) return;
    _matrix = matrix;
    _scheme = scheme;
    notifyListeners();
  }

  /// Uses [matrix], `null` for the default HUD.
  set matrix(final HudColorMatrix? matrix) {
    final value = matrix ?? HudColorMatrix.standard;
    if (value == _matrix) return;
    _matrix = value;
    notifyListeners();
  }

  File? _file;
  StreamSubscription<FileSystemEvent>? _subscription;
  Timer? _debounce;
  Timer? _poll;

  /// Where the game keeps the colours the player chose, `null` if this
  /// platform is not known to.
  static File? configurationFile() {
    try {
      // `Options/Bindings/Custom.4.2.binds` and
      // `Options/Graphics/GraphicsConfigurationOverride.xml` are neighbours.
      final options = inputBindingsCustomFile().parent.parent;
      return File(
        path.join(
          options.path,
          'Graphics',
          'GraphicsConfigurationOverride.xml',
        ),
      );
    } on Object {
      return null;
    }
  }

  /// Follows [file] - the configuration file of the game by default - and
  /// applies what it says now and whenever the game changes it. Without such a
  /// file, or if it holds no colours, the default HUD is used.
  void watch([final File? file]) {
    stopWatching();
    final target = _file = file ?? configurationFile();
    if (target == null) return;
    _load();
    final directory = target.parent;
    if (directory.existsSync()) {
      // The game replaces the file instead of changing it in place: watch the
      // directory.
      try {
        _subscription = directory.watch().listen((final event) {
          // A file moved over the configuration file is reported with its old
          // name, and the new one as its destination.
          final names = [
            path.basename(event.path),
            if (event is FileSystemMoveEvent && event.destination != null)
              path.basename(event.destination!),
          ];
          if (names.contains(path.basename(target.path))) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 300), _load);
          }
        }, onError: (final Object e) => debugPrint('E.D.N.A. HUD colours: $e'));
      } on Object catch (error) {
        debugPrint('E.D.N.A. HUD colours: cannot watch: $error');
      }
    }
    // The directory may not exist yet, and watching can silently stop.
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  void stopWatching() {
    _subscription?.cancel();
    _subscription = null;
    _debounce?.cancel();
    _poll?.cancel();
    _file = null;
  }

  void _load() {
    final file = _file;
    if (file == null) return;
    HudColorMatrix? parsed;
    try {
      if (file.existsSync()) {
        parsed = HudColorMatrix.tryParse(file.readAsStringSync());
      }
    } on Object catch (error) {
      debugPrint('E.D.N.A. HUD colours: ${file.path}: $error');
    }
    matrix = parsed;
  }
}
