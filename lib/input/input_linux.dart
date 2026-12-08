import 'package:edna/l10n/tr.dart';
// Linux implementation of the `input` library.
//
// Key presses are emitted at the operating system level through the kernel's
// uinput facility (`/dev/uinput`): the kernel creates real input devices which
// every application of the session - including the Elite Dangerous process
// running under Proton/Wine - sees as if they were physically attached. This
// is in contrast to the Windows implementation which injects events into the
// currently focused window.
//
// Requirements:
//  * the `uinput` kernel module has to be loaded (`sudo modprobe uinput`)
//  * the process needs write access to `/dev/uinput`, e.g. through a udev
//    rule like `KERNEL=="uinput", GROUP="input", MODE="0660"` combined with a
//    membership of the `input` group

import 'dart:ffi' as ffi;
import 'dart:io' show Directory, FileSystemException;
import 'dart:typed_data' show ByteData, Endian;

import 'package:ffi/ffi.dart' show calloc, Utf8, Utf8Pointer, StringUtf8Pointer;

import 'linux_key_codes.dart';

/// `true` on Linux where key presses can be emitted through uinput.
const supported = true;

/// The path of the kernel's uinput interface.
const String uinputDevicePath = '/dev/uinput';

/// The sysfs directory listing all input devices of the system.
const String sysInputDevicesPath = '/sys/class/input';

/// The name of the shared virtual keyboard, see [keyboardDevice].
const String virtualKeyboardName = 'E.D.N.A. Virtual Keyboard';

/// The name of the shared virtual mouse, see [mouseDevice].
const String virtualMouseName = 'E.D.N.A. Virtual Mouse';

/// The default time a key is held down by [pressKey] and [pressKeyCode].
const Duration defaultKeyHoldDuration = Duration(milliseconds: 20);

/// `BUS_USB` of the Linux input subsystem, the bus type virtual devices report.
const int busUsb = 0x03;

// ioctl request numbers, encoded with _IOW(UINPUT_IOCTL_BASE, nr, size), see
// <linux/uinput.h>.
const int _uiDevCreate = 0x00005501;
const int _uiDevDestroy = 0x00005502;
const int _uiDevSetup = 0x405c5503;
const int _uiSetEvbit = 0x40045564;
const int _uiSetKeybit = 0x40045565;
const int _uiSetRelbit = 0x40045566;

// Event types and values of the Linux input subsystem, see
// <linux/input-event-codes.h>.
const int _evSyn = 0x00;
const int _evKey = 0x01;
const int _evRel = 0x02;
const int _synReport = 0x00;
const int _keyReleased = 0;
const int _keyPressed = 1;

// Fields of `struct uinput_setup`: four 16 bit ids of `struct input_id`,
// followed by `char name[UINPUT_MAX_NAME_SIZE]` and a `__u32`.
const int _setupNameOffset = 8;
const int _setupNameLength = 80;
const int _setupSize = _setupNameOffset + _setupNameLength + 4;

// Flags of `open()`.
const int _oWritable = 0x00001; // O_WRONLY
const int _oNonBlock = 0x00800; // O_NONBLOCK
const int _oCloseExec = 0x80000; // O_CLOEXEC

// Error numbers of `errno` which have a known cause.
const int _eNoEnt = 2;
const int _eAcces = 13;
const int _eBusy = 16;
const int _eInval = 22;

// `struct input_event` is a `timeval` followed by `__u16 type`, `__u16 code`
// and `__s32 value`, which is 24 bytes on 64 bit and 16 bytes on 32 bit.
final int _inputEventSize = ffi.sizeOf<ffi.IntPtr>() * 2 + 8;
final int _eventTypeOffset = ffi.sizeOf<ffi.IntPtr>() * 2;

/// Time to wait for the kernel to register a newly created device.
const Duration _registrationTimeout = Duration(seconds: 2);

/// An error which occurred while talking to the kernel's uinput interface.
final class UinputException implements Exception {
  UinputException(final String action, {this.errno, this.path})
    : message = 'Could not $action';

  /// What was attempted.
  final String message;

  /// The error number returned by the kernel, if any.
  final int? errno;

  /// The path of the affected device node, if any.
  final String? path;

  /// A hint on how to fix the error, if it has a known cause.
  String? get hint => switch (errno) {
    _eNoEnt => tr(
      'the uinput kernel module is not available, load it with '
      '`sudo modprobe uinput`',
    ),
    _eAcces => tr(
      '{path} is not writable, add a udev rule like '
      '`KERNEL=="uinput", GROUP="input", MODE="0660"` and add the '
      'user to the `input` group',
      {'path': uinputDevicePath},
    ),
    _eBusy => tr(
      'the device is busy, key codes can only be registered before the '
      'device is created',
    ),
    _ => null,
  };

  @override
  String toString() {
    final buffer = StringBuffer(message);
    if (path != null) {
      buffer.write(' ($path)');
    }
    if (errno != null) {
      buffer.write(': errno $errno');
    }
    final hint = this.hint;
    if (hint != null) {
      buffer.write('; $hint');
    }
    return buffer.toString();
  }
}

/// A single `input_event` as written to the uinput interface.
typedef _RawEvent = ({int type, int code, int value});

/// A virtual input device created through the kernel's uinput interface.
///
/// Devices are created with [UinputDevice.open], report a fixed set of key
/// codes and are destroyed again with [dispose]. Events are emitted with
/// [UinputDevice.press], [UinputDevice.keyDown] and [UinputDevice.keyUp].
final class UinputDevice {
  /// Creates a virtual device named [name] which reports [keyCodes] (`EV_KEY`
  /// codes) and the relative axes [relativeAxes].
  ///
  /// The key codes have to be registered before the device is created, they
  /// cannot be added later. Use [LinuxKeyCodes.keyboardCodes] and
  /// [LinuxKeyCodes.mouseButtonCodes] unless a device with a restricted set of
  /// keys is needed.
  ///
  /// Throws a [UinputException] if the uinput interface cannot be used.
  factory UinputDevice.open({
    required final String name,
    required final Iterable<int> keyCodes,
    final Iterable<int> relativeAxes = const <int>[],
    final String devicePath = uinputDevicePath,
    final int busType = busUsb,
    final int vendorId = 0x0001,
    final int productId = 0x0001,
    final int version = 0x0001,
  }) {
    final fd = _open(devicePath);
    try {
      final existingEntries = _register(
        fd,
        name: name,
        keyCodes: keyCodes,
        relativeAxes: relativeAxes,
        busType: busType,
        vendorId: vendorId,
        productId: productId,
        version: version,
        devicePath: devicePath,
      );
      return UinputDevice._(
        name: name,
        fd: fd,
        devicePath: devicePath,
        keyCodes: keyCodes,
        existingSysfsEntries: existingEntries,
      );
    } on UinputException {
      _Libc.close(fd);
      rethrow;
    }
  }

  UinputDevice._({
    required this.name,
    required final int fd,
    required this.devicePath,
    required final Iterable<int> keyCodes,
    required final Set<String> existingSysfsEntries,
  }) : _fd = fd,
       _keyCodes = Set<int>.of(keyCodes),
       _existingSysfsEntries = existingSysfsEntries;

  /// The name the device is registered under.
  final String name;

  /// The path of the uinput interface this device was created through.
  final String devicePath;

  final Set<int> _keyCodes;
  final Set<String> _existingSysfsEntries;
  final Set<int> _heldKeyCodes = <int>{};

  int _fd;
  Future<void>? _registration;

  /// The key codes currently held down on this device.
  Set<int> get heldKeyCodes => Set<int>.unmodifiable(_heldKeyCodes);

  /// Whether this device is open, see [dispose].
  bool get isOpen => _fd >= 0;

  /// Completes once the kernel had the chance to set up the device.
  ///
  /// Events emitted before the device is registered are dropped, so [press]
  /// waits for the registration to finish. The returned future completes -
  /// without an error - even if the device never shows up in sysfs.
  Future<void> ready() => _registration ??= _waitForRegistration();

  /// Presses the key with the given [keyCode] down and up again.
  ///
  /// Throws an [ArgumentError] if this device does not report [keyCode].
  Future<void> press(
    final int keyCode, {
    final Duration holdDuration = defaultKeyHoldDuration,
  }) async {
    await ready();
    keyDown(keyCode);
    if (holdDuration > Duration.zero) {
      await Future<void>.delayed(holdDuration);
    }
    keyUp(keyCode);
  }

  /// Holds the key with the given [keyCode] down until [keyUp] is called.
  void keyDown(final int keyCode) {
    _emit(keyCode, _keyPressed);
    _heldKeyCodes.add(keyCode);
  }

  /// Releases the key with the given [keyCode], see [keyDown].
  void keyUp(final int keyCode) {
    _emit(keyCode, _keyReleased);
    _heldKeyCodes.remove(keyCode);
  }

  /// Releases all keys currently held down on this device.
  void releaseHeldKeys() {
    for (final keyCode in _heldKeyCodes.toList(growable: false)) {
      keyUp(keyCode);
    }
  }

  /// Releases all held keys and destroys the device.
  void dispose() {
    if (!isOpen) {
      return;
    }
    releaseHeldKeys();
    // The device vanishes along with the process, so a failing
    // UI_DEV_DESTROY is not worth an error.
    _Libc.ioctlValue(_fd, _uiDevDestroy, 0);
    _Libc.close(_fd);
    _fd = -1;
  }

  @override
  String toString() => 'UinputDevice($name, ${_keyCodes.length} keys)';

  void _emit(final int keyCode, final int value) {
    if (!isOpen) {
      throw UinputException(
        'write to the closed device $name',
        path: devicePath,
      );
    }
    if (!_keyCodes.contains(keyCode)) {
      throw ArgumentError.value(
        keyCode,
        'keyCode',
        '$name does not report this key code',
      );
    }
    _write(<_RawEvent>[
      (type: _evKey, code: keyCode, value: value),
      (type: _evSyn, code: _synReport, value: 0),
    ]);
  }

  void _write(final List<_RawEvent> events) {
    final size = _inputEventSize * events.length;
    final buffer = calloc<ffi.Uint8>(size);
    try {
      final data = ByteData.sublistView(buffer.asTypedList(size));
      for (var index = 0; index < events.length; index++) {
        final event = events[index];
        final offset = _inputEventSize * index;
        // The timestamps are left at zero, the kernel fills in monotonically
        // increasing ones.
        data.setUint16(offset + _eventTypeOffset, event.type, Endian.host);
        data.setUint16(offset + _eventTypeOffset + 2, event.code, Endian.host);
        data.setInt32(offset + _eventTypeOffset + 4, event.value, Endian.host);
      }
      final written = _Libc.write(_fd, buffer, size);
      if (written != size) {
        throw UinputException(
          'write ${events.length} event(s) to $devicePath',
          errno: _errno(),
          path: devicePath,
        );
      }
    } finally {
      calloc.free(buffer);
    }
  }

  Future<void> _waitForRegistration() async {
    final deadline = DateTime.now().add(_registrationTimeout);
    while (!_isRegistered()) {
      if (DateTime.now().isAfter(deadline)) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// Whether the kernel created an input device since this device was created.
  bool _isRegistered() {
    try {
      return Directory(sysInputDevicesPath)
          .listSync(followLinks: false)
          .map((entity) => _basename(entity.path))
          .any((entry) => !_existingSysfsEntries.contains(entry));
    } on FileSystemException {
      return false;
    }
  }
}

/// Opens the shared virtual keyboard, creating it on first access.
///
/// The device reports all keyboard key codes known to [LinuxKeyCodes].
UinputDevice get keyboardDevice => _keyboard ??= UinputDevice.open(
  name: virtualKeyboardName,
  keyCodes: LinuxKeyCodes.keyboardCodes,
);

/// Opens the shared virtual mouse, creating it on first access.
///
/// The device reports the mouse buttons known to [LinuxKeyCodes] as well as
/// the axes needed to move the pointer and to scroll.
UinputDevice get mouseDevice => _mouse ??= UinputDevice.open(
  name: virtualMouseName,
  keyCodes: LinuxKeyCodes.mouseButtonCodes,
  relativeAxes: LinuxKeyCodes.mouseAxes,
);

/// Releases all keys held by the shared devices and destroys them.
///
/// New devices are created on the next use of [pressKey] and its friends.
void closeDevices() {
  _keyboard?.dispose();
  _mouse?.dispose();
  _keyboard = null;
  _mouse = null;
}

/// Emits a key press (down and up again) of the key called [key].
///
/// [key] can be a native Linux key name (`KEY_A`), a name used by Elite
/// Dangerous bindings files (`Key_A`, `Mouse_1`) or a numeric key code, see
/// [LinuxKeyCodes.resolve].
///
/// Throws an [ArgumentError] for unknown keys and a [UinputException] if the
/// uinput interface cannot be used.
Future<void> pressKey(final String key) =>
    pressKeyCode(LinuxKeyCodes.require(key));

/// Emits a key press (down and up again) of the key with the given [keyCode].
Future<void> pressKeyCode(
  final int keyCode, {
  final Duration holdDuration = defaultKeyHoldDuration,
}) => _deviceFor(keyCode).press(keyCode, holdDuration: holdDuration);

/// Holds the key called [key] down until [keyUp] is called.
Future<void> keyDown(final String key) =>
    keyDownCode(LinuxKeyCodes.require(key));

/// Holds the key with the given [keyCode] down until [keyUpCode] is called.
Future<void> keyDownCode(final int keyCode) async {
  final device = _deviceFor(keyCode);
  await device.ready();
  device.keyDown(keyCode);
}

/// Releases the key called [key], see [keyDown].
Future<void> keyUp(final String key) => keyUpCode(LinuxKeyCodes.require(key));

/// Releases the key with the given [keyCode], see [keyDownCode].
Future<void> keyUpCode(final int keyCode) async {
  final device = _deviceFor(keyCode);
  await device.ready();
  device.keyUp(keyCode);
}

/// Releases all keys currently held down by the shared devices.
Future<void> releaseAllKeys() async {
  for (final device in <UinputDevice?>[_keyboard, _mouse]) {
    device?.releaseHeldKeys();
  }
}

/// `null` if key presses can be emitted, otherwise the reason why the uinput
/// interface cannot be used.
String? availabilityError() {
  try {
    _Libc.close(_open(uinputDevicePath));
    return null;
  } on UinputException catch (error) {
    return error.toString();
  }
}

UinputDevice _deviceFor(final int keyCode) =>
    LinuxKeyCodes.isMouseButton(keyCode) ? mouseDevice : keyboardDevice;

UinputDevice? _keyboard;
UinputDevice? _mouse;

/// Opens the uinput interface, returning the file descriptor.
int _open(final String path) {
  final nativePath = path.toNativeUtf8();
  try {
    final fd = _Libc.open(nativePath, _oWritable | _oNonBlock | _oCloseExec);
    if (fd < 0) {
      throw UinputException('open $path', errno: _errno(), path: path);
    }
    return fd;
  } finally {
    calloc.free(nativePath);
  }
}

/// Registers [keyCodes] and [relativeAxes] on the device behind [fd] and
/// creates it.
///
/// Returns the names of the sysfs entries which existed before creation, used
/// by [UinputDevice._isRegistered].
Set<String> _register(
  final int fd, {
  required final String name,
  required final Iterable<int> keyCodes,
  required final Iterable<int> relativeAxes,
  required final int busType,
  required final int vendorId,
  required final int productId,
  required final int version,
  required final String devicePath,
}) {
  final existingEntries = _sysfsEntries();

  _request(
    fd,
    _uiSetEvbit,
    _evKey,
    devicePath: devicePath,
    description: 'enable key events of $name',
  );
  if (relativeAxes.isNotEmpty) {
    _request(
      fd,
      _uiSetEvbit,
      _evRel,
      devicePath: devicePath,
      description: 'enable relative events of $name',
    );
  }
  for (final keyCode in keyCodes) {
    _request(
      fd,
      _uiSetKeybit,
      keyCode,
      devicePath: devicePath,
      description: 'register key code $keyCode of $name',
    );
  }
  for (final axis in relativeAxes) {
    _request(
      fd,
      _uiSetRelbit,
      axis,
      devicePath: devicePath,
      description: 'register axis $axis of $name',
    );
  }

  _setup(
    fd,
    name: name,
    busType: busType,
    vendorId: vendorId,
    productId: productId,
    version: version,
    devicePath: devicePath,
  );

  _request(
    fd,
    _uiDevCreate,
    0,
    devicePath: devicePath,
    description: 'create device $name',
  );

  return existingEntries;
}

/// Sets the ids and the name of the device behind [fd] using `UI_DEV_SETUP`.
void _setup(
  final int fd, {
  required final String name,
  required final int busType,
  required final int vendorId,
  required final int productId,
  required final int version,
  required final String devicePath,
}) {
  final setup = calloc<ffi.Uint8>(_setupSize);
  try {
    final bytes = setup.asTypedList(_setupSize);
    final data = ByteData.sublistView(bytes);
    data.setUint16(0, busType, Endian.host);
    data.setUint16(2, vendorId, Endian.host);
    data.setUint16(4, productId, Endian.host);
    data.setUint16(6, version, Endian.host);

    final nativeName = name.toNativeUtf8();
    try {
      const longestName = _setupNameLength - 1; // Leave room for the NUL.
      final nameLength = nativeName.length < longestName
          ? nativeName.length
          : longestName;
      bytes.setRange(
        _setupNameOffset,
        _setupNameOffset + nameLength,
        nativeName.cast<ffi.Uint8>().asTypedList(nameLength),
      );
    } finally {
      calloc.free(nativeName);
    }

    if (_Libc.ioctlPointer(fd, _uiDevSetup, setup.cast()) < 0 &&
        _errno() != _eInval) {
      throw UinputException(
        'set up device $name',
        errno: _errno(),
        path: devicePath,
      );
    }
    // Kernels older than 4.5 do not know UI_DEV_SETUP, the device is created
    // without a name in that case.
  } finally {
    calloc.free(setup);
  }
}

void _request(
  final int fd,
  final int request,
  final int value, {
  required final String devicePath,
  required final String description,
}) {
  if (_Libc.ioctlValue(fd, request, value) < 0) {
    throw UinputException(description, errno: _errno(), path: devicePath);
  }
}

Set<String> _sysfsEntries() {
  try {
    return Directory(sysInputDevicesPath)
        .listSync(followLinks: false)
        .map((entity) => _basename(entity.path))
        .toSet();
  } on FileSystemException {
    return <String>{};
  }
}

String _basename(final String path) {
  final separator = path.lastIndexOf('/');
  return separator < 0 ? path : path.substring(separator + 1);
}

/// The error number of the last failed C library call, see `errno(3)`.
///
/// Only meaningful directly after a call which reported failure.
int _errno() => _Libc.errnoLocation().value;

/// The libc functions used to talk to uinput, resolved lazily on first use.
abstract final class _Libc {
  static final ffi.DynamicLibrary _process = ffi.DynamicLibrary.process();

  /// `int open(const char *path, int flags)`
  static final int Function(ffi.Pointer<Utf8> path, int flags) open = _process
      .lookupFunction<
        ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Int32),
        int Function(ffi.Pointer<Utf8>, int)
      >('open');

  /// `int ioctl(int fd, unsigned long request, int value)`
  ///
  /// `ioctl` is variadic, so a separate signature is needed for every type of
  /// argument.
  static final int Function(int fd, int request, int value) ioctlValue =
      _process.lookupFunction<
        ffi.Int32 Function(ffi.Int32, ffi.UnsignedLong, ffi.Int32),
        int Function(int, int, int)
      >('ioctl');

  /// `int ioctl(int fd, unsigned long request, void *argument)`
  static final int Function(int fd, int request, ffi.Pointer<ffi.Void> argument)
  ioctlPointer = _process
      .lookupFunction<
        ffi.Int32 Function(ffi.Int32, ffi.UnsignedLong, ffi.Pointer<ffi.Void>),
        int Function(int, int, ffi.Pointer<ffi.Void>)
      >('ioctl');

  /// `ssize_t write(int fd, const void *buffer, size_t count)`
  static final int Function(int fd, ffi.Pointer<ffi.Uint8> buffer, int count)
  write = _process
      .lookupFunction<
        ffi.IntPtr Function(ffi.Int32, ffi.Pointer<ffi.Uint8>, ffi.Size),
        int Function(int, ffi.Pointer<ffi.Uint8>, int)
      >('write');

  /// `int close(int fd)`
  static final int Function(int fd) close = _process
      .lookupFunction<ffi.Int32 Function(ffi.Int32), int Function(int)>(
        'close',
      );

  /// `int *__errno_location(void)`
  ///
  /// The address of the thread local `errno`, which `dart:ffi` does not
  /// expose.
  static final ffi.Pointer<ffi.Int32> Function() errnoLocation = _process
      .lookupFunction<
        ffi.Pointer<ffi.Int32> Function(),
        ffi.Pointer<ffi.Int32> Function()
      >('__errno_location');
}
