import 'dart:ffi' as ffi;
import 'dart:io' show Directory, File, Platform;

import 'package:ffi/ffi.dart' show calloc, StringUtf8Pointer;

import 'libc_linux.dart';
import 'x52_display.dart';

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
