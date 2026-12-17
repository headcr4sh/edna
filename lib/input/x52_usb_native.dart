import 'dart:async' show StreamTransformer, unawaited;
import 'dart:ffi' as ffi;
import 'dart:io' show Directory, File, Platform;
import 'dart:typed_data' show ByteData, Endian, Uint8List;

import 'package:ffi/ffi.dart' show calloc, StringUtf8Pointer;

import 'input_linux.dart'
    show keyUpCode, keyDownCode, mouseDevice, UinputDevice;
import 'libc_linux.dart';
import 'x52_display.dart';
import 'x52_mouse.dart';

/// The display of the X52 is written on Linux only, see [X52Display].
final bool x52Supported = Platform.isLinux;

/// Where the kernel lists the USB devices, and where their files are.
const String _sysUsbDevices = '/sys/bus/usb/devices';

// `_IOWR('U', 0, struct usbdevfs_ctrltransfer)`, see <linux/usbdevice_fs.h>:
// the struct is 24 bytes on 64 bit systems.
const int _usbdevfsControl = 0xc0185500;
const int _ctrlTransferSize = 24;

// open(2) flags and errno values with a known meaning here.
const int _oReadWrite = 0x0002;
const int _oCloseExec = 0x80000;
const int _ePerm = 1;
const int _eNoEnt = 2;
const int _eNoDev = 19;
const int _eAcces = 13;

/// Opens the first X52 in sysfs by its device file in `/dev/bus/usb`.
({X52Device? device, X52Status status, String? detail}) openX52() {
  final found = _find();
  if (found == null) {
    return (device: null, status: X52Status.notFound, detail: null);
  }
  final pathPointer = found.path.toNativeUtf8();
  final fd = Libc.open(pathPointer, _oReadWrite | _oCloseExec);
  final error = fd < 0 ? libcErrno() : 0;
  calloc.free(pathPointer);
  if (fd >= 0) {
    return (
      device: _UsbX52(fd, found.path),
      status: X52Status.ready,
      detail: found.name,
    );
  }
  return switch (error) {
    _eAcces ||
    _ePerm => (device: null, status: X52Status.noAccess, detail: found.path),
    _eNoEnt ||
    _eNoDev => (device: null, status: X52Status.notFound, detail: null),
    _ => (device: null, status: X52Status.failed, detail: 'errno $error'),
  };
}

/// The device file and the name of the first X52 connected.
({String path, String name})? _find() {
  final Iterable<Directory> devices;
  try {
    devices = Directory(_sysUsbDevices).listSync().whereType<Directory>();
  } on Exception {
    return null;
  }
  for (final device in devices) {
    String read(final String name) {
      try {
        return File('${device.path}/$name').readAsStringSync().trim();
      } on Exception {
        return '';
      }
    }

    if (int.tryParse(read('idVendor'), radix: 16) != x52Vendor ||
        !x52Products.contains(int.tryParse(read('idProduct'), radix: 16))) {
      continue;
    }
    final bus = int.tryParse(read('busnum'));
    final number = int.tryParse(read('devnum'));
    if (bus == null || number == null) continue;
    final path =
        '/dev/bus/usb/${'$bus'.padLeft(3, '0')}/${'$number'.padLeft(3, '0')}';
    final product = read('product');
    return (path: path, name: product.isEmpty ? 'X52' : product);
  }
  return null;
}

/// An X52 opened through usbfs. Control requests to the device need no claim
/// on an interface: the HID driver keeps the stick.
class _UsbX52 implements X52Device {
  _UsbX52(this._fd, this._path);

  int _fd;

  /// The device file, which udev removes when the stick is unplugged.
  final String _path;

  @override
  bool get attached => _fd >= 0 && File(_path).existsSync();
  final ffi.Pointer<ffi.Uint8> _transfer = calloc<ffi.Uint8>(_ctrlTransferSize);

  @override
  void command(final int index, final int value) {
    if (_fd < 0) throw const X52Exception(X52Status.notFound, 'closed');
    // struct usbdevfs_ctrltransfer: bRequestType, bRequest, wValue, wIndex,
    // wLength (no data), timeout in ms, and the data pointer (NULL).
    final bytes = _transfer.asTypedList(_ctrlTransferSize)
      ..fillRange(0, _ctrlTransferSize, 0);
    bytes[0] = 0x40; // vendor request to the device, host to device
    bytes[1] = 0x91;
    bytes[2] = value & 0xff;
    bytes[3] = value >> 8 & 0xff;
    bytes[4] = index & 0xff;
    bytes[5] = index >> 8 & 0xff;
    bytes[8] = 1000 & 0xff;
    bytes[9] = 1000 >> 8;
    if (Libc.ioctlPointer(_fd, _usbdevfsControl, _transfer.cast()) < 0) {
      final error = libcErrno();
      throw X52Exception(
        error == _eNoDev || error == _eNoEnt
            ? X52Status.notFound
            : X52Status.failed,
        'errno $error',
      );
    }
  }

  @override
  void close() {
    if (_fd < 0) return;
    Libc.close(_fd);
    _fd = -1;
    calloc.free(_transfer);
  }
}

/// Where the kernel lists the input devices; their files are in
/// `/dev/input`.
const String _sysInput = '/sys/class/input';

// `_IOR('E', 0x40 + abs, struct input_absinfo)`, see <linux/input.h>: six
// 32 bit values - value, minimum, maximum, fuzz, flat, resolution.
const int _eviocgabs = 0x80184540;
const int _absInfoSize = 24;
const int _absMax = 0x3f;

// `_IOC(_IOC_READ, 'E', 0x18, len)`, see <linux/input.h>: the buttons held
// down, one bit each, up to `KEY_MAX` (0x2ff).
const int _keyBytes = 0x300 ~/ 8;
const int _eviocgkey = 0x80004518 | _keyBytes << 16;
const int _oReadOnly = 0x0000;

/// The size of a `struct input_event` on 64 bit systems: the time (16
/// bytes), then type, code and value.
const int _eventSize = 24;

/// Opens the events of the first X52 Pro with a ministick: the two axes of
/// a range of 0 to 15 (4 bits, see libx52's `x52pro_controller_map.md`).
({X52Ministick? stick, X52Status status, String? detail}) openX52Ministick() {
  final List<String> names;
  try {
    names = [
      for (final entry in Directory(_sysInput).listSync())
        if (entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty)
            case final name when name.startsWith('event'))
          name,
    ]..sort();
  } on Exception {
    return (stick: null, status: X52Status.notFound, detail: null);
  }
  for (final name in names) {
    String read(final String file) {
      try {
        return File(
          '$_sysInput/$name/device/id/$file',
        ).readAsStringSync().trim();
      } on Exception {
        return '';
      }
    }

    if (int.tryParse(read('vendor'), radix: 16) != x52Vendor ||
        !x52Products.contains(int.tryParse(read('product'), radix: 16))) {
      continue;
    }
    final path = '/dev/input/$name';
    final pathPointer = path.toNativeUtf8();
    final fd = Libc.open(pathPointer, _oReadOnly | _oCloseExec);
    final error = fd < 0 ? libcErrno() : 0;
    calloc.free(pathPointer);
    if (fd < 0) {
      return error == _eAcces || error == _ePerm
          ? (stick: null, status: X52Status.noAccess, detail: path)
          : (stick: null, status: X52Status.notFound, detail: null);
    }
    final axes = <int>[];
    final info = calloc<ffi.Uint8>(_absInfoSize);
    try {
      for (var code = 0; code <= _absMax; code++) {
        if (Libc.ioctlPointer(fd, _eviocgabs + code, info.cast()) < 0) {
          continue;
        }
        final data = ByteData.sublistView(info.asTypedList(_absInfoSize));
        if (data.getInt32(4, Endian.host) == 0 &&
            data.getInt32(8, Endian.host) == 15) {
          axes.add(code);
        }
      }
    } finally {
      calloc.free(info);
      Libc.close(fd);
    }
    if (axes.length < 2) continue;
    return (
      stick: _EvdevMinistick(path, axes[0], axes[1]),
      status: X52Status.ready,
      detail: path,
    );
  }
  return (stick: null, status: X52Status.notFound, detail: null);
}

/// The events of the X52 read from its evdev file; reading does not grab
/// the device: the game reads it as before.
class _EvdevMinistick implements X52Ministick {
  _EvdevMinistick(this._path, this.xAxis, this.yAxis);

  final String _path;

  @override
  final int xAxis, yAxis;

  @override
  double get centre => 7.5;

  @override
  Set<int> pressed() {
    final path = _path.toNativeUtf8();
    final fd = Libc.open(path, _oReadOnly | _oCloseExec);
    calloc.free(path);
    if (fd < 0) return const {};
    final bits = calloc<ffi.Uint8>(_keyBytes);
    try {
      if (Libc.ioctlPointer(fd, _eviocgkey, bits.cast()) < 0) return const {};
      final bytes = bits.asTypedList(_keyBytes);
      return {
        for (var code = 0; code < _keyBytes * 8; code++)
          if (bytes[code ~/ 8] & 1 << code % 8 != 0) code,
      };
    } finally {
      calloc.free(bits);
      Libc.close(fd);
    }
  }

  @override
  Stream<X52InputEvent> get events => File(_path).openRead().transform(
    StreamTransformer.fromBind((final chunks) async* {
      var rest = Uint8List(0);
      await for (final chunk in chunks) {
        final bytes = Uint8List.fromList([...rest, ...chunk]);
        final whole = bytes.length - bytes.length % _eventSize;
        final data = ByteData.sublistView(bytes);
        for (var offset = 0; offset < whole; offset += _eventSize) {
          yield (
            type: data.getUint16(offset + 16, Endian.host),
            code: data.getUint16(offset + 18, Endian.host),
            value: data.getInt32(offset + 20, Endian.host),
          );
        }
        rest = bytes.sublist(whole);
      }
    }),
  );

  @override
  void close() {}
}

/// Holds the left Shift of E.D.N.A.'s virtual keyboard [down], or lets go.
void x52ShiftKey(final bool down) {
  const leftShift = 42; // KEY_LEFTSHIFT
  unawaited(down ? keyDownCode(leftShift) : keyUpCode(leftShift));
}

/// E.D.N.A.'s virtual mouse; throws if uinput cannot be used.
X52Pointer x52Pointer() => _UinputPointer(mouseDevice);

class _UinputPointer implements X52Pointer {
  _UinputPointer(this._mouse) {
    // Events before the kernel set the device up are lost.
    unawaited(_mouse.ready());
  }

  final UinputDevice _mouse;

  @override
  void moveBy(final int dx, final int dy) => _mouse.moveBy(dx, dy);

  @override
  void button(final int code, {required final bool down}) =>
      down ? _mouse.keyDown(code) : _mouse.keyUp(code);

  @override
  void scroll(final int steps) => _mouse.scroll(steps);

  /// The virtual mouse is shared: it stays.
  @override
  void close() {}
}
