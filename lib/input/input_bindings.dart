import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'package:edna/debug/app_log.dart' as app;
import 'dart:io' show File, FileSystemEvent, FileSystemException;
import 'package:flutter/foundation.dart' show ChangeNotifier, listEquals;
import 'package:path/path.dart' as path;
import 'package:xml/xml.dart'
    show XmlElement, XmlException, XmlStringExtension, XmlDocument;

import './input_bindings_file.dart' show inputBindingsCustomFile;

/// The name Elite Dangerous uses for the device of a control which has not
/// been bound to anything.
const String noInputDevice = '{NoDevice}';

const _defaultSyncDebounce = Duration(milliseconds: 250);
const _defaultSyncRetryDelay = Duration(milliseconds: 150);
const _maxSyncAttempts = 5;

bool _mapEquals<K extends Object, V extends Object>(
  final Map<K, V> left,
  final Map<K, V> right,
) {
  if (identical(left, right)) {
    return true;
  }
  if (left.length != right.length) {
    return false;
  }
  return left.entries.every((entry) => right[entry.key] == entry.value);
}

int _mapHash<K extends Object, V extends Object>(final Map<K, V> map) =>
    Object.hashAll(
      map.entries.map((entry) => Object.hash(entry.key, entry.value)),
    );

/// A single input of a device (a keyboard key, a mouse button, a joystick
/// button, ...) an [InputAction] can be bound to.
class InputBinding {
  /// The binding of a control which is not bound to anything.
  const InputBinding.unbound() : this();

  const InputBinding({
    this.device = noInputDevice,
    this.key = '',
    this.modifiers = const [],
  });

  /// Creates a binding from an XML element which carries the `Device` and
  /// `Key` attributes (`<Primary Device="Keyboard" Key="Key_A" />`).
  ///
  /// Returns [InputBinding.unbound] if [element] is `null` or if it does not
  /// carry the attributes.
  static InputBinding fromXmlElement(final XmlElement? element) {
    if (element == null) {
      return const InputBinding.unbound();
    }
    return InputBinding(
      device: element.getAttribute('Device') ?? noInputDevice,
      key: element.getAttribute('Key') ?? '',
      modifiers: List.unmodifiable(
        element.childElements
            .where((child) => child.localName == 'Modifier')
            .map(InputBinding.fromXmlElement),
      ),
    );
  }

  /// Name of the device the input originates from, e.g. `Keyboard`, `Mouse`,
  /// `Joystick` or [noInputDevice].
  final String device;

  /// Symbolic name of the key/button/axis on [device], e.g. `Key_A`,
  /// `Mouse_1` or `Joy_Pov0_Down`. Empty for unbound controls.
  final String key;

  /// Inputs which must be held while pressing [key]. These can be on
  /// different devices, for example a mouse button and a joystick.
  final List<InputBinding> modifiers;

  /// Elite Dangerous sometimes encloses device names in braces.
  String get deviceName => device.replaceAll(_deviceBraces, '').toLowerCase();
  static final _deviceBraces = RegExp('[{}]');

  bool get isKeyboard => deviceName == 'keyboard';

  /// The in-game key name, with any modifiers, for controls and menus.
  String get label {
    final name = key.startsWith('Key_') ? key.substring(4) : key;
    final words = name.split(RegExp('(?<=[a-z0-9])(?=[A-Z])|_'));
    return [
      for (final modifier in modifiers) modifier.label,
      words
          .map(
            (word) => word.isEmpty
                ? word
                : word[0].toUpperCase() + word.substring(1).toLowerCase(),
          )
          .join(' '),
    ].join(' + ');
  }

  /// `true` if this binding points to an actual device input.
  bool get isBound => device != noInputDevice && key.isNotEmpty;

  @override
  bool operator ==(final Object other) =>
      other is InputBinding &&
      other.device == device &&
      other.key == key &&
      listEquals(other.modifiers, modifiers);

  @override
  int get hashCode => Object.hash(device, key, Object.hashAll(modifiers));

  @override
  String toString() => isBound ? '$device:$key' : 'unbound';
}

/// Kind of a control entry in an Elite Dangerous bindings file.
enum InputActionKind {
  /// A digital control with a primary and a secondary binding.
  button,

  /// An analog control (axis) with a single binding.
  axis,
}

/// One control action of an Elite Dangerous bindings file, e.g.
/// `<YawLeftButton>`, `<PrimaryFire>` or `<ThrottleAxis>`.
class InputAction {
  const InputAction({
    required this.name,
    required this.kind,
    this.primary = const InputBinding.unbound(),
    this.secondary = const InputBinding.unbound(),
    this.toggleOn,
    this.inverted = false,
    this.deadzone = 0.0,
  });

  /// Name of the action as used by Elite Dangerous, e.g. `HyperSuperCombination`.
  final String name;

  /// Whether this action is a digital control or an analog axis.
  final InputActionKind kind;

  /// The primary binding of this action.
  ///
  /// For [InputActionKind.axis] actions this is the only binding (the
  /// `<Binding>` element of the axis).
  final InputBinding primary;

  /// The alternative binding of this action.
  ///
  /// Always unbound for [InputActionKind.axis] actions.
  final InputBinding secondary;

  /// `true` if the action toggles instead of having to be held down.
  ///
  /// `null` if the action does not offer that choice at all.
  final bool? toggleOn;

  /// `true` if an axis is inverted. Always `false` for buttons.
  final bool inverted;

  /// Deadzone of an axis in the range `0.0` - `1.0`. Always `0.0` for buttons.
  final double deadzone;

  /// `true` if this action is bound to at least one device input.
  bool get isBound => primary.isBound || secondary.isBound;

  /// All device inputs this action is bound to, in the order in which they
  /// appear in the bindings file. Unbound slots are omitted.
  List<InputBinding> get bindings =>
      [primary, secondary].where((b) => b.isBound).toList(growable: false);

  @override
  bool operator ==(final Object other) =>
      other is InputAction &&
      other.name == name &&
      other.kind == kind &&
      other.primary == primary &&
      other.secondary == secondary &&
      other.toggleOn == toggleOn &&
      other.inverted == inverted &&
      other.deadzone == deadzone;

  @override
  int get hashCode =>
      Object.hash(name, kind, primary, secondary, toggleOn, inverted, deadzone);

  @override
  String toString() =>
      'InputAction($name: ${kind.name}, primary: $primary, secondary: $secondary'
      '${toggleOn != null ? ', toggleOn: $toggleOn' : ''}'
      '${kind == InputActionKind.axis ? ', inverted: $inverted, deadzone: $deadzone' : ''})';
}

/// The parsed contents of an Elite Dangerous bindings file (`*.binds`).
///
/// A bindings file is a flat list of control elements below its `<Root>`
/// element. Four shapes are distinguished:
///
/// * digital controls: `<YawLeftButton><Primary .../><Secondary .../></YawLeftButton>`,
///   optionally followed by `<ToggleOn Value="0|1" />`,
/// * analog controls: `<ThrottleAxis><Binding .../><Inverted Value="0" /><Deadzone Value="0.0" /></ThrottleAxis>`,
/// * numeric/named settings: `<MouseSensitivity Value="1.00000000" />`,
/// * textual settings: `<KeyboardLayout>en-US</KeyboardLayout>`.
class InputPreset {
  InputPreset({
    this.name,
    this.majorVersion,
    this.minorVersion,
    final Map<String, InputAction>? actions,
    final Map<String, String>? settings,
    final List<String>? unsupportedEntries,
  }) : actions = Map.unmodifiable(actions ?? const {}),
       settings = Map.unmodifiable(settings ?? const {}),
       unsupportedEntries = List.unmodifiable(unsupportedEntries ?? const []);

  /// Parses the XML [source] of an Elite Dangerous bindings file.
  ///
  /// Throws a [FormatException] if [source] is no valid XML or if it does not
  /// have the expected `<Root>` element.
  factory InputPreset.parse(final String source) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(_withoutByteOrderMark(source).trim());
    } on XmlException catch (e) {
      throw FormatException(
        'Not a valid Elite Dangerous bindings file: ${e.message}',
      );
    }

    final XmlElement root;
    try {
      root = document.rootElement;
    } on XmlException catch (e) {
      throw FormatException(
        'Not a valid Elite Dangerous bindings file: ${e.message}',
      );
    }
    if (root.localName != 'Root') {
      throw FormatException(
        'Unexpected root element <${root.qualifiedName}>, expected <Root>',
      );
    }

    final actions = <String, InputAction>{};
    final settings = <String, String>{};
    final unsupported = <String>[];

    for (final element in root.childElements) {
      final name = element.localName;
      if (element.getElement('Primary') != null ||
          element.getElement('Secondary') != null ||
          element.getElement('Binding') != null) {
        final axis = element.getElement('Binding') != null;
        actions[name] = InputAction(
          name: name,
          kind: axis ? InputActionKind.axis : InputActionKind.button,
          primary: InputBinding.fromXmlElement(
            axis
                ? element.getElement('Binding')
                : element.getElement('Primary'),
          ),
          secondary: InputBinding.fromXmlElement(
            element.getElement('Secondary'),
          ),
          toggleOn: _parseFlag(element, 'ToggleOn'),
          inverted: _parseFlag(element, 'Inverted') ?? false,
          deadzone:
              double.tryParse(
                element.getElement('Deadzone')?.getAttribute('Value') ?? '',
              ) ??
              0.0,
        );
      } else {
        final value = element.getAttribute('Value');
        if (value != null) {
          settings[name] = value;
        } else if (element.childElements.isEmpty &&
            element.innerText.trim().isNotEmpty) {
          settings[name] = element.innerText.trim();
        } else {
          unsupported.add(name);
        }
      }
    }

    return InputPreset(
      name: root.getAttribute('PresetName'),
      majorVersion: int.tryParse(root.getAttribute('MajorVersion') ?? ''),
      minorVersion: int.tryParse(root.getAttribute('MinorVersion') ?? ''),
      actions: actions,
      settings: settings,
      unsupportedEntries: unsupported,
    );
  }

  /// Value of the `PresetName` attribute of the bindings file, e.g. `Custom`.
  final String? name;

  /// Value of the `MajorVersion` attribute of the bindings file.
  final int? majorVersion;

  /// Value of the `MinorVersion` attribute of the bindings file.
  final int? minorVersion;

  /// All digital and analog controls, keyed by their action name.
  final Map<String, InputAction> actions;

  /// All non-control settings (mouse sensitivity, keyboard layout, ...),
  /// keyed by their element name.
  final Map<String, String> settings;

  /// Names of elements in the bindings file which could not be interpreted.
  ///
  /// Kept for diagnostic purposes only, Elite Dangerous bindings files usually
  /// do not contain such elements.
  final List<String> unsupportedEntries;

  /// The digital controls of this preset.
  Iterable<InputAction> get buttons =>
      actions.values.where((action) => action.kind == InputActionKind.button);

  /// The analog controls of this preset.
  Iterable<InputAction> get axes =>
      actions.values.where((action) => action.kind == InputActionKind.axis);

  /// All controls which are bound to at least one device input.
  Iterable<InputAction> get boundActions =>
      actions.values.where((action) => action.isBound);

  /// Looks up the control with the given [name].
  InputAction? operator [](final String name) => actions[name];

  /// All controls which are bound to the given device input.
  List<InputAction> actionsBoundTo(final InputBinding binding) => actions.values
      .where((action) => action.bindings.contains(binding))
      .toList(growable: false);

  @override
  bool operator ==(final Object other) =>
      other is InputPreset &&
      other.name == name &&
      other.majorVersion == majorVersion &&
      other.minorVersion == minorVersion &&
      _mapEquals(other.actions, actions) &&
      _mapEquals(other.settings, settings);

  @override
  int get hashCode => Object.hash(
    name,
    majorVersion,
    minorVersion,
    _mapHash(actions),
    _mapHash(settings),
  );

  @override
  String toString() =>
      'InputPreset(${name ?? '<unnamed>'} $majorVersion.$minorVersion, ${actions.length} actions, ${settings.length} settings)';
}

String _withoutByteOrderMark(final String source) =>
    source.startsWith('\u{FEFF}') ? source.substring(1) : source;

bool? _parseFlag(final XmlElement parent, final String name) {
  final value = parent.getElement(name)?.getAttribute('Value');
  if (value == null) {
    return null;
  }
  return value == '1' || value.toLowerCase() == 'true';
}

/// Keeps the key bindings of the locally installed Elite Dangerous installation
/// in memory and keeps them in sync with the bindings file on disk.
///
/// The bindings file is owned by Elite Dangerous: the game (and its external
/// controls configuration) writes it, E.D.N.A. only reads it. A file system
/// watcher is registered on the directory which contains the file, so that
/// changes made in the game become visible in E.D.N.A. without a restart.
/// [notifyListeners] is called whenever the parsed contents actually changed.
///
/// Access to the local file system is only available when E.D.N.A. runs in
/// server mode, so instances of this class are only created in that mode -
/// currently by `LocalActionEmitter`, which uses them to find the key an action
/// is bound to.
///
/// ```dart
/// final bindings = InputBindings.custom();
/// bindings.addListener(() => debugPrint(bindings.preset.toString()));
/// await bindings.reload(); // force an initial read, otherwise the
///                          // watcher will catch up on its own.
/// ```
class InputBindings with ChangeNotifier {
  /// Tracks the custom bindings file of the local Elite Dangerous installation.
  ///
  /// Throws an `Exception` if the location of the custom bindings file cannot
  /// be determined on the current platform, see [inputBindingsCustomFile].
  factory InputBindings.custom({final Duration? syncDebounce}) => InputBindings(
    file: inputBindingsCustomFile(),
    syncDebounce: syncDebounce,
  );

  /// Tracks the given bindings [_file].
  InputBindings({required this._file, final Duration? syncDebounce})
    : _syncDebounce = syncDebounce ?? _defaultSyncDebounce {
    _watch();
    _scheduleSync();
  }

  final File _file;
  final Duration _syncDebounce;

  InputPreset? _preset;
  Object? _lastError;
  DateTime? _lastSynchronized;
  StreamSubscription<FileSystemEvent>? _watchSubscription;
  Timer? _syncTimer;
  Future<void> _syncQueue = Future.value();
  bool _closed = false;

  /// The bindings file which is being watched.
  File get file => _file;

  /// The currently known contents of the bindings file.
  ///
  /// `null` if the file does not exist (or could not be read at all, yet).
  InputPreset? get preset => _preset;

  /// The point in time at which the bindings file has been read last
  /// successfully.
  DateTime? get lastSynchronized => _lastSynchronized;

  /// `true` if the bindings file exists and has been read successfully.
  bool get isAvailable => _preset != null;

  /// The error of the last attempt to read the bindings file, `null` if the
  /// last attempt succeeded - or has not happened, yet, see [isAvailable].
  Object? get lastError => _lastError;

  /// The control with the given action [name], if any.
  InputAction? action(final String name) => _preset?[name];

  /// All controls which are bound to at least one device input.
  Iterable<InputAction> get boundActions =>
      _preset?.boundActions ?? const <InputAction>[];

  /// Re-reads and re-parses the bindings file.
  ///
  /// Waits for a synchronization which is already in progress. If the file is
  /// currently being written by Elite Dangerous (and therefore truncated or
  /// malformed), reading is retried a few times before the previously known
  /// state is kept.
  Future<void> reload() {
    _syncQueue = _syncQueue.then(
      (_) => _sync(),
      onError: (Object e, StackTrace s) {
        app.log(
          'Failed to synchronize input bindings',
          name: 'InputBindings',
          error: e,
          stackTrace: s,
        );
      },
    );
    return _syncQueue;
  }

  /// Stops watching the bindings file and forgets its contents.
  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    _syncTimer?.cancel();
    _syncTimer = null;
    final subscription = _watchSubscription;
    _watchSubscription = null;
    unawaited(subscription?.cancel());
    _preset = null;
    _lastError = null;
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }

  void _watch() {
    final directory = _file.parent;
    if (!directory.existsSync()) {
      app.log(
        'Cannot watch input bindings, "${directory.path}" does not exist',
        name: 'InputBindings',
        level: 900,
      );
      return;
    }
    try {
      // The game replaces the file instead of modifying it in place, so watch
      // the containing directory instead of the file itself.
      _watchSubscription = directory
          .watch(events: FileSystemEvent.all)
          .listen(
            _onFileEvent,
            onError: (Object error, StackTrace stackTrace) {
              app.log(
                'Input bindings watcher failed',
                name: 'InputBindings',
                error: error,
                stackTrace: stackTrace,
              );
            },
            cancelOnError: false,
          );
      app.log(
        'Watching input bindings: "${_file.path}"',
        name: 'InputBindings',
      );
    } on FileSystemException catch (e, s) {
      app.log(
        'Cannot watch input bindings',
        name: 'InputBindings',
        error: e,
        stackTrace: s,
      );
    }
  }

  /// File system events which indicate that the contents of the bindings file
  /// might have changed.
  static const _relevantEvents = {
    FileSystemEvent.create,
    FileSystemEvent.modify,
    FileSystemEvent.delete,
    FileSystemEvent.move,
  };

  void _onFileEvent(final FileSystemEvent event) {
    if (!_relevantEvents.contains(event.type) ||
        path.basename(event.path) != path.basename(_file.path)) {
      return;
    }
    app.log('Input bindings file changed: $event', name: 'InputBindings');
    _scheduleSync();
  }

  /// Coalesces the (often bursty) file system events into a single reload.
  void _scheduleSync() {
    if (_closed) {
      return;
    }
    _syncTimer?.cancel();
    _syncTimer = Timer(_syncDebounce, () {
      unawaited(reload());
    });
  }

  Future<void> _sync() async {
    if (_closed) {
      return;
    }

    InputPreset? parsed;
    Object? lastError;
    for (var attempt = 1; attempt <= _maxSyncAttempts; attempt++) {
      lastError = null;
      try {
        if (!_file.existsSync()) {
          parsed = null;
          break;
        }
        parsed = InputPreset.parse(await _file.readAsString());
        break;
      } on FormatException catch (e, s) {
        lastError = e;
        app.log(
          'Input bindings file seems to be incompletely written',
          name: 'InputBindings',
          error: e,
          stackTrace: s,
        );
      } on FileSystemException catch (e, s) {
        lastError = e;
        app.log(
          'Could not read the input bindings file',
          name: 'InputBindings',
          error: e,
          stackTrace: s,
        );
      }
      if (attempt < _maxSyncAttempts) {
        await Future.delayed(_defaultSyncRetryDelay);
      }
    }

    if (_closed) {
      return;
    }
    _lastError = lastError;
    if (lastError != null) {
      // Keep the last known state if the file could not be read at all.
      notifyListeners();
      return;
    }

    if (_preset == parsed) {
      return;
    }
    _preset = parsed;
    _lastSynchronized = DateTime.now();
    app.log('Input bindings synchronized: $_preset', name: 'InputBindings');
    notifyListeners();
  }

  @override
  String toString() => 'InputBindings(${_file.path})';
}
