import 'dart:ffi' as ffi;

import 'package:ffi/ffi.dart' show StringUtf8Pointer, calloc;

import 'device_lights.dart' show LightException, LightStatus;
import 'hidraw.dart' show HidPort;
import 'libc_linux.dart';

/// hidraw is there on Linux, where `dart:ffi` is.
const bool hidrawSupported = true;

// open(2) flags and errno values with a known meaning here.
const int _oReadWrite = 0x0002;
const int _oNonBlock = 0x0800;
const int _oCloseExec = 0x80000;
const int _ePerm = 1;
const int _eAgain = 11;
const int _eAcces = 13;

/// The longest feature report asked for or sent.
const int _maxFeature = 256;

/// `HIDIOCSFEATURE(len)` and `HIDIOCGFEATURE(len)` of linux/hidraw.h: read
/// and write, type 'H', numbers 6 and 7.
int _featureIoctl(final int number, final int length) =>
    3 << 30 | length << 16 | 0x48 << 8 | number;

/// Opens the hidraw device file [node], such as `/dev/hidraw8`, for
/// reports of [reportSize] bytes without waiting; throws a [LightException]
/// where it cannot.
HidPort openHidraw(final String node, final int reportSize) {
  final path = node.toNativeUtf8();
  final fd = Libc.open(path, _oReadWrite | _oNonBlock | _oCloseExec);
  final error = fd < 0 ? libcErrno() : 0;
  calloc.free(path);
  if (fd >= 0) return _Hidraw(fd, reportSize);
  throw LightException(
    error == _eAcces || error == _ePerm
        ? LightStatus.noAccess
        : LightStatus.failed,
    'errno $error',
  );
}

class _Hidraw implements HidPort {
  _Hidraw(this._fd, this._size)
    : _buffer = calloc<ffi.Uint8>(
        (_size + 1) > _maxFeature ? _size + 1 : _maxFeature,
      );

  int _fd;
  final int _size;

  /// The report number and a report.
  final ffi.Pointer<ffi.Uint8> _buffer;

  /// The interfaces spoken to have no numbered reports: the report number,
  /// the first byte hidraw expects, is 0.
  @override
  void write(final List<int> report) {
    _buffer[0] = 0;
    for (var i = 0; i < _size; i++) {
      _buffer[i + 1] = i < report.length ? report[i] : 0;
    }
    final count = Libc.write(_fd, _buffer, _size + 1);
    if (count < 0) _fail();
    if (count != _size + 1) {
      throw const LightException(LightStatus.failed, 'incomplete HID write');
    }
  }

  @override
  List<int>? read() {
    final count = Libc.read(_fd, _buffer, _size + 1);
    if (count > 0) return [for (var i = 0; i < count; i++) _buffer[i]];
    if (count == 0) {
      throw const LightException(LightStatus.failed, 'HID device disconnected');
    }
    final error = libcErrno();
    if (error == _eAgain) return null;
    throw LightException(LightStatus.failed, 'errno $error');
  }

  @override
  void setFeature(final List<int> report) {
    final length = report.length.clamp(0, _maxFeature);
    for (var i = 0; i < length; i++) {
      _buffer[i] = report[i];
    }
    final request = _featureIoctl(6, length);
    if (Libc.ioctlPointer(_fd, request, _buffer.cast()) < 0) _fail();
  }

  @override
  List<int> getFeature(final int id, final int length) {
    final size = length.clamp(1, _maxFeature);
    for (var i = 0; i < size; i++) {
      _buffer[i] = 0;
    }
    _buffer[0] = id;
    final count = Libc.ioctlPointer(
      _fd,
      _featureIoctl(7, size),
      _buffer.cast(),
    );
    if (count < 0) _fail();
    return [for (var i = 0; i < count; i++) _buffer[i]];
  }

  Never _fail() =>
      throw LightException(LightStatus.failed, 'errno ${libcErrno()}');

  @override
  void close() {
    if (_fd < 0) return;
    Libc.close(_fd);
    _fd = -1;
    calloc.free(_buffer);
  }
}
